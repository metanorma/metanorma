require_relative "log_html"
require_relative "../metanorma/diagnostic/catalog"

module Metanorma
  module Utils
    class Log
      attr_accessor :suppress_log
      attr_reader :suppression

      # messages: hash of message IDs to {error, severity, category}
      # severity: 0: abort; 1: serious; 2: not serious; 3: info only
      #
      # suppression: optional object answering
      #   action_for(id:, message:, category:, severity:, location:)
      # returning nil or { action: :off | :reclassify | :exclude | :allow,
      # reason: String, severity: Integer } (severity for :reclassify).
      # :off, :exclude and :allow route to the suppressed store (audited,
      # never silently dropped); :reclassify overrides the entry's
      # severity before any severity-based decision. Declarative
      # validation suppression, metanorma-standoc#1369.
      def initialize(messages = {})
        @log = {}
        @suppressed_messages = []
        @suppression_overrides = {}
        @suppress_log = { severity: 4, category: [], error_ids: [],
                          error_regexes: [], locations: [] }
        # copies: the message tables are frozen for the worker Ractors
        @msg = messages.transform_values do |v|
          v.merge(error: v[:error]
            .encode("UTF-8", invalid: :replace, undef: :replace))
        end
      end

      def catalog
        @catalog ||= Metanorma::Diagnostic::Catalog.new(@msg)
      end

      def add_msg(messages)
        catalog.register(messages)
        @msg.merge!(messages)
      end

      # pass Nokogiri XML in, to record where all the anchors and ids
      # are in the target document. The ranges are built on first use
      # by a location filter, so documents without location suppression
      # never pay for them.
      def add_error_ranges(xml)
        @error_ranges_doc = xml
        @anchor_ranges = nil
      end

      def anchor_ranges
        @anchor_ranges ||=
          @error_ranges_doc && AnchorRanges.new(@error_ranges_doc)
      end

      def add_prep(id)
        id = id.to_sym
        definition = @msg[id] or raise "Logging: Error #{id} is not defined!"
        return if legacy_logging_disabled?(definition)
        return if suppress_log?(id) && !invocation_policy?([id])

        @log[definition[:category]] ||= []
        definition
      end

      def legacy_ids(id)
        [id.to_s, *Array(@msg.dig(id.to_sym, :answers_to)).map(&:to_s)]
      end

      def add(id, loc, display: true, params: [], stage: :validation)
        check_stage(stage)
        id = catalog.reference(id)
        if @msg.dig(id.to_sym, :rule_id)
          return emit(catalog_diagnostic(id, loc, params, stage),
                      display: display)
        end

        add_legacy(id, loc, params, stage, display)
      end

      def add_legacy(id, loc, params, stage, display)
        m = add_prep(id) or return
        msg = create_entry(loc, m[:error], m[:severity], id, params)
        return if suppressed_message?(msg[:error]) && !invocation_policy?([id])
        return unless keep_after_suppression?(msg, m, id, loc)

        record_entry(m[:category], msg, stage)
        display_entry(m[:category], loc, msg, display)
      end

      # filter_locations matches the hash entry on anchor || id; the
      # diagnostic is filtered on the same value so the two agree.
      def record_entry(category, msg, stage)
        @log[category] << msg
        diagnostic = Metanorma::Diagnostic.from_log_entry(msg, stage:)
        # message_ref (the @msg key, set by from_log_entry) is for i18n
        # lookup; message keeps the interpolated text as the fallback.
        diagnostic.policy = msg[:policy] if msg[:policy]
        store_diagnostic(diagnostic, msg[:anchor] || msg[:id])
      end

      # Rejects a stage outside Diagnostic::STAGES before #add records
      # anything, so the hash store and #diagnostics never disagree.
      def check_stage(stage)
        Metanorma::Diagnostic::STAGES.include?(stage.to_s) and return
        raise ArgumentError, "stage is `#{stage}`, must be one of " \
                             "#{Metanorma::Diagnostic::STAGES.join(', ')}"
      end

      # Applies the suppression hook's action to msg (defn is the message
      # definition from the messages table). Returns false when
      # the hook drops the entry (it is recorded in suppressed_messages).
      # Reclassification precedes every severity-based decision, so a
      # severity-0 (abort) entry reclassified away never aborts, and the
      # active log carries the configured severity.
      def keep_after_suppression?(msg, defn, id, loc)
        action = suppression_action(msg, defn, id, loc)
        # ::Hash: Metanorma::Utils::Hash shadows the core constant here
        action.is_a?(::Hash) or return true
        if %i(off exclude allow).include?(action[:action])
          record_suppressed(msg, action)
          return false
        end
        action[:action] == :reclassify and msg[:severity] = action[:severity]
        action[:action] == :escalate and msg[:policy] = "error"
        true
      end

      def display_entry(category, loc, msg, display)
        loc = loc.nil? ? "" : "(#{current_location(loc)[0]}): "
        suppress_display?(category, loc, msg, display) or
          warn "#{category}: #{loc}#{msg[:error]}"
      end

      # Single entry point for stages that already hold a Diagnostic.
      # The same suppression as #add applies: error id, category and
      # severity filters, message patterns, and the suppression hook (a
      # reclassification updates the diagnostic's severity and policy;
      # one the hook drops is audited in suppressed_messages, as in #add).
      # Returns nil when the diagnostic is suppressed. Location filtering
      # is applied on read, in #diagnostics, on node_anchor || node_id.
      #
      # A diagnostic whose message_ref names a defined message (e.g. the
      # RNG channel's STANDOC_7) answers to that id as well as its
      # rule_id in every filter and suppression rule, takes the message's
      # severity when it has none, and is also recorded in the hash store
      # under the message id, so err.html lists it as #add would.
      def emit(diagnostic, display: true)
        catalog.apply(diagnostic)
        keep_diagnostic?(diagnostic) or return nil
        record_message_entry(diagnostic, display)
        store_diagnostic(diagnostic,
                         diagnostic.node_anchor || diagnostic.node_id)
      end

      # Diagnostics after suppression (entries dropped by #add or #emit
      # never get here) and location filtering, with the rule
      # filter_locations applies to the hash store.
      def diagnostics
        list = @diagnostics || []
        filter_locations? and list = list.reject do |d, range_id|
          entry_in_suppress_range?({ error_ids: diagnostic_ids(d) }, range_id)
        end
        Metanorma::Diagnostic::Report.aggregate(list.map(&:first))
      end

      # The ids a diagnostic answers to: its rule_id, then the message id
      # its message_ref names, when that message is defined.
      def diagnostic_ids(diagnostic)
        ref = message_id(diagnostic)
        legacy = ref && @msg[ref.to_sym][:legacy_id]
        [diagnostic.rule_id.to_s, ref, legacy].compact.uniq
      end

      def message_id(diagnostic)
        ref = diagnostic.message_ref.to_s
        @msg.key?(ref.to_sym) ? ref : nil
      end

      def catalog_diagnostic(id, loc, params, stage)
        location, anchor, node_id = current_location(loc)
        entry = { location: location, anchor: anchor, id: node_id,
                  line: line(loc, ""), context: context(loc) }
        catalog.build(id, entry, params, stage)
      end

      def record_message_entry(diagnostic, display)
        id = message_id(diagnostic) or return
        category = @msg[id.to_sym][:category]
        entry = diagnostic_entry(diagnostic)
        entry[:error_ids] = diagnostic_ids(diagnostic)
        (@log[category] ||= []) << entry
        loc = entry[:location]
        display_entry(category, loc.empty? ? nil : loc, entry, display)
      end

      def store_diagnostic(diagnostic, range_id)
        (@diagnostics ||= []) << [diagnostic, range_id]
        diagnostic
      end

      def keep_diagnostic?(diagnostic)
        return false if @novalid

        action = diagnostic_suppression_action(diagnostic)
        suppression = apply_policy(diagnostic, action)
        return !diagnostic_filtered?(diagnostic) unless suppression

        record_suppressed(diagnostic_entry(diagnostic), suppression)
        false
      end

      # A document or invocation may re-enable a catalog-suppressed rule.
      # Only a suppression that survives resolution goes to the audit.
      def apply_policy(diagnostic, action)
        case action&.[](:action)
        when :off, :exclude, :allow then return action
        when :reclassify
          reclassify_diagnostic(diagnostic, action[:severity])
        when :escalate then diagnostic.policy = "error"
        end
        return unless diagnostic.policy == "suppressed"

        { reason: "suppressed by catalog (#{diagnostic.rule_id})" }
      end

      # An explicit invocation policy takes precedence over the document's
      # log-filter-* attributes, including delayed location filtering.
      def invocation_policy?(ids)
        @invocation or return false
        ids = legacy_ids(ids.first) if ids.one?
        category = ids.lazy.filter_map { |id| @msg.dig(id.to_sym, :category) }
          .first
        !!@invocation.policy_for_ids(ids, category)
      end

      def diagnostic_filtered?(diagnostic)
        ids = diagnostic_ids(diagnostic)
        return false if invocation_policy?(ids)

        severity = diagnostic.severity
        (!severity.nil? && @suppress_log[:severity] <= severity) ||
          suppressed_message?(diagnostic.message.to_s) ||
          ids.any? { |id| rule_filtered?(id) }
      end

      def rule_filtered?(id)
        @suppress_log[:error_ids].include?(id) ||
          @suppress_log[:category].include?(@msg.dig(id.to_sym, :category))
      end

      # A caller-installed hook is the fallback for documents that have
      # no configuration of their own on a shared log.
      def suppression=(hook)
        @default_suppression = hook
        configure_suppression(nil, [], nil)
      end

      # A taste catalog supersedes the flavor's severity actions for
      # these codes. Keep the inherited message filters for each alias.
      def configure_suppression(config, taste_codes, higher, invocation: nil)
        @suppression = config || @default_suppression
        @invocation = invocation
        @suppression_overrides = {}
        return if config.nil? || taste_codes.empty?

        filters = config.content_filters
        effective = higher ? filters.merge(higher) : filters
        @suppression_overrides = taste_codes.to_h { |code| [code, effective] }
      end

      def diagnostic_suppression_action(diagnostic)
        hook = @suppression_overrides.fetch(diagnostic.rule_id, @suppression)
        hook or return nil
        ids = diagnostic_ids(diagnostic)
        ref = message_id(diagnostic) || ids.first
        hook_action(hook, ids, message: diagnostic.message,
                               category: @msg.dig(ref.to_sym, :category),
                               severity: diagnostic.severity,
                               location: diagnostic.node_anchor)
      end

      # Resolve all aliases before category fallback. Custom hooks
      # implement the original single-id contract.
      def hook_action(hook, ids, **details)
        if hook.respond_to?(:action_for_ids)
          return hook.action_for_ids(ids, **details.slice(:message, :category))
        end

        ids.each do |id|
          action = hook.action_for(id:, **details)
          action.is_a?(::Hash) and return action
        end
        nil
      end

      # A hash-store entry (create_entry's keys) for an emitted
      # diagnostic, so the suppressed audit has one shape for #add and
      # #emit. A diagnostic naming a defined message is entered under
      # that message id, at "XML Line N:C" when it has neither an
      # anchor nor an element ID.
      def diagnostic_entry(diagnostic)
        line = diagnostic.source_span&.line
        anchor = diagnostic.node_anchor
        msg_id = message_id(diagnostic)
        { error_id: diagnostic_ids(diagnostic).last,
          location: entry_location(diagnostic, msg_id),
          severity: diagnostic.severity, error: diagnostic.message,
          context: diagnostic.context || "",
          line: format("%06d", line.to_i), anchor: anchor,
          id: diagnostic.node_id }
      end

      def entry_location(diagnostic, msg_id)
        ref = diagnostic.node_anchor || diagnostic.node_id
        return "ID #{ref}" if ref

        span = diagnostic.source_span
        (msg_id && span&.line) or return ""
        format("XML Line %06d:%s", span.line, span.column)
      end

      def reclassify_diagnostic(diagnostic, severity)
        diagnostic.severity = severity
        diagnostic.policy = Metanorma::Diagnostic::SEVERITY_POLICY[severity]
      end

      # Entries suppressed by the suppression hook: normal message shape,
      # plus the suppression reason and the severity before suppression.
      # The store is per-instance, like @log.
      attr_reader :suppressed_messages

      def suppressed?
        !@suppressed_messages.empty?
      end

      # internal, but left public: this class has no private surface and
      # flavors re-open it
      #
      # A message whose definition lists answers_to (ids of the rule it
      # restates in a later stage, e.g. ISODOC_1 restating STANDOC_38)
      # takes the first action given for its own id, then for those ids.
      def suppression_action(msg, definition, id, loc)
        @suppression or return nil
        hook_action(@suppression, legacy_ids(id),
                    message: msg[:error], category: definition[:category],
                    severity: msg[:severity], location: loc)
      end

      def record_suppressed(msg, action)
        @suppressed_messages << msg.merge(suppressed_by: action[:reason],
                                          original_severity: msg[:severity])
      end

      # The build gate: the diagnostics (after suppression, reclassification
      # and location filtering) whose policy resolves to error. A non-empty
      # list fails the build.
      def gate_failures
        diagnostics.select { |d| d.policy == "error" }
      end

      # Severity-0 messages only; the build gate is #gate_failures.
      def abort_messages
        @log.values.each_with_object([]) do |v, m|
          v.each do |e|
            e[:severity].zero? and m << e[:error]
          end
        end
      end

      def messages
        @log.values.each_with_object([]) do |v, m|
          v.each do |e|
            m << e
          end
        end
      end

      def legacy_logging_disabled?(definition)
        @novalid ||
          (definition[:category] && /^Fetching /.match?(definition[:error]))
      end

      def suppress_log?(id)
        @suppress_log[:severity] <= @msg[id][:severity] ||
          rule_filtered?(id.to_s)
      end

      # Message-text suppressions (`log-filter-error-regex`): drop entries
      # whose interpolated message matches any pattern, without suppressing
      # the other messages sharing the same code.
      def suppressed_message?(text)
        Array(@suppress_log[:error_regexes]).any? { |re| re.match?(text) }
      end

      def suppress_display?(category, _loc, _msg, display)
        ["Metanorma XML Syntax", "Relaton"].include?(category) ||
          !display
      end

      def create_entry(loc, msg, severity, error_id, params)
        loc_str, anchor, node_id = current_location(loc)
        item = { error_id: error_id, location: loc_str, severity: severity,
                 error: interpolate_msg(msg, params), context: context(loc),
                 line: line(loc, msg), anchor: anchor, id: node_id }
        if item[:error].include?(" :: ")
          a = item[:error].split(" :: ", 2)
          item[:context] = a[1]
          item[:error] = a[0]
        end
        item
      end

      def interpolate_msg(msg, params)
        # Count %s placeholders in the message
        placeholder_count = msg.scan(/%s/).length
        interpolation_params = if params.empty?
                                 ::Array.new(placeholder_count, "")
                               else
                                 params
                               end
        placeholder_count.zero? ? msg : (msg % interpolation_params)
      end

      def current_location(node)
        anchor = nil
        id = nil
        ret = if node.nil? then ""
              elsif node.respond_to?(:id) && !node.id.nil? then "ID #{node.id}"
              elsif node.respond_to?(:id) && node.id.nil? &&
                  node.respond_to?(:parent)
                while !node.nil? && node.id.nil?
                  node = node.parent
                end
                node.nil? ? "" : "ID #{node.id}"
              elsif node.respond_to?(:to_xml) && node.respond_to?(:parent)
                loc, anchor, id = xml_current_location(node)
                loc
              elsif node.is_a? String then node
              elsif node.respond_to?(:lineno) && !node.lineno.nil? &&
                  !node.lineno.empty?
                "Asciidoctor Line #{'%06d' % node.lineno}"
              elsif node.respond_to?(:line_number) && !node.line_number.nil?
                "XML Line #{'%06d' % node.line_number}"
              elsif node.respond_to?(:parent)
                while !node.nil? &&
                    (!node.respond_to?(:level) || node.level.positive?) &&
                    (!node.respond_to?(:context) || node.context != :section)
                  node = node.parent
                  node.respond_to?(:context) && node&.context == :section and
                    return "Section: #{node.title}"
                end
                "??"
              else "??"
              end
        [ret, anchor, id]
      end

      def xml_current_location(node)
        while !node.nil? && node["id"].nil? && node.respond_to?(:parent)
          node.parent.nil? and break
          node = node.parent
        end
        anchor = node["anchor"]
        id = node["id"]
        loc = node.respond_to?(:parent) ? "ID #{anchor || id}" : ""
        [loc, anchor, id]
      end

      def node_line(node)
        number = node.line_number if node.respond_to?(:line_number)
        return number if number

        node.line if node.respond_to?(:to_xml) && node.respond_to?(:line)
      end

      def line(node, msg)
        if (number = node_line(node))
          format("%06d", number)
        elsif /^XML Line /.match?(msg)
          msg.sub(/^XML Line /, "").sub(/(^[^:]+):.*$/, "\\1")
        else
          "000000"
        end
      end

      def context(node)
        node.is_a? String and return nil
        node.respond_to?(:to_xml) and return human_readable_xml(node)
        node.respond_to?(:to_s) and return node.to_s
        nil
      end

      # try to approximate input, at least for maths
      def human_readable_xml(node)
        ret = node.dup
        ret.xpath(".//*[local-name() = 'stem']").each do |s|
          sub = s.at("./*[local-name() = 'asciimath'] | " \
                     "./*[local-name() = 'latexmath']")
          sub and s.replace(sub)
        end
        ret.to_xml
      end

      def filter_locations?
        @suppress_log[:locations] && !@suppress_log[:locations].empty? or return
        anchor_ranges or return
        true
      end

      def filter_locations
        filter_locations? or return
        @log.transform_values! do |entries|
          entries.reject do |entry|
            # Use anchor if present, otherwise use id
            entry_in_suppress_range?(entry, entry[:anchor] || entry[:id])
          end
        end
      end

      def entry_in_suppress_range_prep(entry)
        entry[:to] ||= entry[:from]
        entry[:error_ids] ||= []
        entry
      end

      def entry_in_suppress_range?(entry, id)
        # Use anchor if present, otherwise use id
        id.nil? and return false
        ranges = anchor_ranges or return false
        @suppress_log[:locations].each do |loc|
          entry_in_suppress_range_prep(loc)
          ranges.in_range?(id, loc[:from], loc[:to]) or next
          return true if location_rule_matches?(loc, entry)
        end
        false
      end

      def location_rule_matches?(loc, entry)
        ids = entry[:error_ids] || [entry[:error_id].to_s]
        return false if invocation_policy?(ids)

        loc[:error_ids].empty? || loc[:error_ids].intersect?(ids)
      end
    end
  end
end
