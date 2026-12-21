require "leptris"
require "leptris/xml/relaxng"
require "leptris/xml/schematron"
require "tempfile"
require "fileutils"
require "pathname"

module Metanorma
  module Standoc
    class Validate
      module Schema
        def schema_location
          self.class.respond_to?(:_file) and ret = self.class::_file
          ret ||= caller_locations(1..1).first.absolute_path
          ret ||= __FILE__
          File.join(File.dirname(ret), schema_file)
        end

        def schema_file
          "standoc-compile.rng"
        end

        def schema_validate(doc, schema)
          Tempfile.open(["tmp", ".xml"], encoding: "UTF-8") do |f|
            schema_validate1(f, doc, schema)
          rescue Leptris::XML::Error => e
            @conv.clean_abort("Schema validation failed with error: #{e}", doc)
          ensure
            f.close!
          end
        end

        # [{ kind:, line:, column:, message: }]: kind is leptris's
        # failure class ("missing-required-attr", ...), nil when unknown.
        def schema_validate_errors(schema, file_path)
          rng = compiled_schema_rng(schema)
          doc = Leptris::XML.parse(File.read(file_path), readonly: true)
          rng.validate_report(doc)
        end

        # The packed toolchain serves gem files from a memfs that the
        # native file layer cannot see: parse_file opens the path
        # through libleptris and dies with "cannot open schema file
        # 'A:/...'" (tebako, metanorma-standoc#1416), while bare
        # RelaxNG.parse cannot compile a schema that uses <include>
        # ("include ...: no base URI"). Materialize the schema and its
        # include closure through Ruby IO into a real directory - each
        # href resolves against its own source file's directory, and
        # the staged tree mirrors that geometry - and compile from
        # there.
        def compiled_schema_rng(schema_path)
          expanded = File.expand_path(schema_path)
          unless File.file?(expanded)
            # A missing or unreadable schema fails the way it always
            # has (the clean-abort contract): parse_file raises on the
            # original path.
            return Leptris::XML::RelaxNG.parse_file(schema_path)
          end

          Dir.mktmpdir(["metanorma_rng"]) do |dir|
            staged = stage_schema_closure(expanded, dir)
            Leptris::XML::RelaxNG.parse_file(staged)
          end
        end

        def stage_schema_closure(schema_path, dir)
          top_dir = File.dirname(schema_path)
          staged = File.join(dir, File.basename(schema_path))
          FileUtils.mkdir_p(File.dirname(staged))
          FileUtils.cp(schema_path, staged)
          copy_include_closure(schema_path, top_dir, dir)
          staged
        end

        def copy_include_closure(source, top_dir, dir)
          pending = [source]
          visited = []
          until pending.empty?
            src = pending.pop
            next if visited.include?(src)

            visited << src
            hrefs(src).each do |href|
              next if href.start_with?("http:", "https:", "file:", "/")

              target = File.expand_path(href, File.dirname(src))
              next unless File.file?(target)

              stage_include_target(target, top_dir, dir)
              pending << target
            end
          end
        end

        def stage_include_target(target, top_dir, dir)
          rel = Pathname.new(target).relative_path_from(Pathname.new(top_dir))
          staged = File.join(dir, rel.to_s)
          FileUtils.mkdir_p(File.dirname(staged))
          FileUtils.cp(target, staged) unless File.exist?(staged)
        end

        def hrefs(path)
          File.read(path).scan(/href="([^"]+)"/).flatten
        end

        def schema_validate1(file, doc, schema)
          file.write(to_xml(doc))
          file.close
          errors = schema_validate_errors(schema, file.path)
          warn "Syntax Valid!" if errors.none?
          errors.each { |e| @log.emit(rng_diagnostic(e)) }
        end

        # Both schema channels emit the same Diagnostic type under the
        # STANDOC_7 message (so err.html and every STANDOC_7 filter and
        # suppression rule still apply); they differ only in the rule_id
        # namespace: rng:<failure kind> and sch:<assertion id>.
        SCHEMA_MESSAGE = "STANDOC_7".freeze
        RNG_RULE = "rng".freeze
        SCH_RULE = "sch".freeze

        def rng_diagnostic(error)
          schema_diagnostic("#{RNG_RULE}:#{error[:kind] || 'invalid'}",
                            error[:message], error[:line], error[:column])
        end

        def schema_diagnostic(rule_id, message, line, column)
          if line.to_i.positive?
            span = Metanorma::Diagnostic::SourceSpan
              .new(line: line.to_i, column: column)
          end
          Metanorma::Diagnostic.new(
            rule_id: rule_id, stage: "validation", message: message,
            message_ref: SCHEMA_MESSAGE, source_span: span
          )
        end

        # By local name: leptris's SVRL document does not answer
        # prefixed XPath for its svrl: elements.
        SVRL_FINDINGS = "//*[local-name() = 'failed-assert' or " \
                        "local-name() = 'successful-report']".freeze
        SVRL_TEXT = "*[local-name() = 'text']".freeze

        # Runs a Schematron schema over the XML at file_path and emits a
        # Diagnostic per failed assert or successful report.
        def schematron_validate(schematron_path, file_path)
          doc = Leptris::XML.parse(File.read(file_path), readonly: true)
          schematron_diagnostics(File.read(schematron_path), doc)
            .each { |d| @log.emit(d) }
        end

        # SVRL locates a finding by an XPath of local names; the span is
        # that node's parser position. ISO Schematron makes the SVRL @id
        # optional (leptris leaves it out), so a finding without one
        # takes the id of an assert or report with its kind and @test in
        # a rule whose context selects the finding's node. Each such check
        # yields at most one finding on that node, so each finding claims
        # one candidate: the first whose text matches its own, else the
        # first left in schema order.
        def schematron_diagnostics(schema_xml, doc)
          svrl = Leptris::XML::Schematron.parse(schema_xml).validate(doc)
          unless svrl.respond_to?(:xpath)
            @conv.clean_abort("Schematron validation failed: #{svrl}", doc)
            return []
          end
          ids = schematron_assert_ids(schema_xml, doc)
          nodes = node_paths(doc)
          svrl.xpath(SVRL_FINDINGS).map do |f|
            schematron_diagnostic(f, ids, nodes)
          end
        end

        def schematron_diagnostic(finding, ids, nodes)
          loc = finding["location"]
          text = squash(finding.at_xpath(SVRL_TEXT)&.text)
          id = finding["id"] || claim_assert_id(ids, finding, text)
          pos = nodes[loc]&.source_position || {}
          schema_diagnostic("#{SCH_RULE}:#{id || 'unnamed'}", text,
                            pos[:line], pos[:col_start])
        end

        def claim_assert_id(ids, finding, text)
          kind = finding.name.end_with?("assert") ? "assert" : "report"
          list = ids[[finding["location"], finding["test"], kind]] or return
          i = list.index { |c| c[:text] == text } || 0
          list.delete_at(i)&.fetch(:id)
        end

        def squash(text)
          text.to_s.gsub(/\s+/, " ").strip
        end

        SCH_PATTERNS = "//*[local-name() = 'pattern']".freeze
        SCH_RULES = "*[local-name() = 'rule'][@context]".freeze
        SCH_CHECKS = "*[local-name() = 'assert' or local-name() = 'report']"
          .freeze

        # { [node path, test, kind] => [{ id:, text: }] } in schema order.
        # Within a pattern only the first rule whose context matches a
        # node fires on it, as in Schematron, so a later rule never
        # claims that node.
        def schematron_assert_ids(schema_xml, doc)
          schema = Leptris::XML.parse(schema_xml, readonly: true)
          schema.xpath(SCH_PATTERNS).each_with_object({}) do |pattern, ids|
            fired = []
            pattern.xpath(SCH_RULES).each do |rule|
              paths = rule_context_paths(rule["context"], doc) - fired
              fired.concat(paths)
              rule_assert_ids(rule, paths, ids)
            end
          end
        end

        def rule_assert_ids(rule, paths, ids)
          rule.xpath(SCH_CHECKS).each do |check|
            kind = check.name.end_with?("assert") ? "assert" : "report"
            cand = { id: check["id"], text: squash(check.text) }
            paths.each do |p|
              (ids[[p, check["test"], kind]] ||= []) << cand
            end
          end
        end

        # A rule context is an XSLT pattern: a relative one matches
        # wherever its last step does, so it is read as //context.
        def rule_context_paths(context, doc)
          xpath = context.start_with?("/") ? context : "//#{context}"
          doc.xpath(xpath).map(&:path)
        rescue StandardError
          []
        end

        def node_paths(doc)
          doc.root.xpath("descendant-or-self::*").to_h { |n| [n.path, n] }
        end

        def validate_document_fragment(xml_fragment)
          f = add_ns_to_fragment(xml_fragment) or
            return [true,
                    "Fragment is not well-formed XML, not validating"]
          begin
            temp_schema, schema = fragment_schema(f.root.name)
            schema or return [false, "Did not expect element #{f.root.name}"]
            validation_errors = schema.validate(f)
            [validation_errors.none? do |x|
              x.to_s.include?("Did not expect element")
            end, validation_errors]
          ensure
            temp_schema.unlink
          end
        end

        def add_ns_to_fragment(xml_fragment)
          f = Nokogiri::XML(xml_fragment, &:strict)
          f.errors.any? || f.root.nil? and return nil
          root_tag = f.root.name
          f.root.namespace or
            f = Nokogiri::XML(xml_fragment
            .sub(/<#{root_tag}([^>]*)>/,
                 "<#{root_tag}\\1 xmlns='#{@conv.xml_namespace}'>"))
          f
        rescue StandardError
          nil
        end

        def fragment_schema(root_element)
          temp_schema = Tempfile.new(["dynamic_schema", ".rng"])
          temp_schema.write(<<~SCHEMA)
                    <grammar xmlns="http://relaxng.org/ns/structure/1.0">
              <include href="#{schema_location}">
                <start combine="choice">
                    <ref name="#{root_element}"/>
                </start>
            </include>
                    </grammar>
          SCHEMA
          temp_schema.close
          [temp_schema, Nokogiri::XML::RelaxNG(File.open(temp_schema.path))]
        rescue StandardError # error because root_element is not in schema
          [temp_schema, nil]
        end

        SVG_NS = "http://www.w3.org/2000/svg".freeze

        # <stem> is no longer stripped: MathML is now explicitly defined in the
        # grammar (basicdoc-models#35), so its attributes (incl.
        # data-metanorma-numberformat) validate directly. metanorma-extension
        # (UnitsML etc.) and <svg> remain any-element and are still stripped.
        WILDCARD_ATTRS = "//metanorma-extension".freeze

        # RelaxNG cannot cope well with wildcard attributes. So we strip
        # any attributes from FormattedString instances (which can contain
        # xs:any markup, and are signalled with @format) before validation.
        def formattedstr_strip(doc)
          doc.xpath(WILDCARD_ATTRS, "m" => SVG_NS).each do |n|
            n.elements.each do |e|
              e.traverse do |e1|
                e1.element? and e1.each { |k, _v| e1.delete(k) } # rubocop:disable Style/HashEachMethods
              end
            end
          end
          doc.xpath("//m:svg", "m" => SVG_NS).each { |n| n.replace("<svg/>") }
          doc
        end

        include ::Metanorma::Standoc::Utils
      end
    end
  end
end
