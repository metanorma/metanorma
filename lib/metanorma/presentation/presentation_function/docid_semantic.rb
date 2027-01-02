require_relative "../../context"

module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    # pubid_parse is a pure function of its input (the flavor registry is
    # process-static), and the same docidentifier strings repeat across a
    # document's references. Each miss runs every registered pubid flavor
    # - and the IEEE-family parses re-register their parsanol grammar per
    # call (profiled at ~54% of a warm smol collection build). Results
    # memoize per Ractor; the cap bounds memory on adversarial input.
    PUBID_PARSE_MEMO_MAX = 100_000

    # Wrap token sub-spans of a standard docidentifier (publisher, document
    # number, part, year, ...) in <span class="..."> markers for CSS styling.
    # Flavors opt in by overriding `annotate_docid?`; they customise span
    # class naming via `std_docid_span_classes`. Pubid parsing is shared.
    def std_docid_semantic(id)
      annotate_docid?(id) or return id
      id.nil? || id.empty? || id == "IEV" || /^\[?\d+\]?$/.match?(id) and
        return id
      nbsp = id.include?("\u00a0")
      bracket = id.match?(/\A\[.+\]\Z/m)
      id = id.gsub("\u00a0", " ").sub(/\A\[(.+)\]\Z/m, "\\1")
      ret = std_docid_span_classes(std_docid_semantic_parse(id))
      std_docid_semantic_restore_format(ret, nbsp, bracket)
    end

    def std_docid_semantic_parse(id)
      result = pubid_parse(id)
      # Pubid::Ieee in particular happily parses any "letters+digits" token
      # as an IEEE Std identifier and synthesises an "IEEE Std" prefix that
      # wasn't in the input (e.g. "REF4" -> "IEEE Std REF4"). Refuse to
      # annotate when the parser has invented structure not present in the
      # input -- detected by a non-identity round-trip.
      return std_docid_semantic_full(id) if result.nil?

      result
    rescue StandardError
      std_docid_semantic_full(id)
    end

    # pubid 2 has no universal Pubid::Registry.parse: try each registered
    # flavor. Outcomes:
    #   1. A flavor round-trips the input AND renders annotation markup —
    #      return it (some flavors' renderers ignore annotated: and
    #      return plain text; those need the regex fallback below).
    #   2. A flavor parses but synthesizes structure the input lacks
    #      (e.g. "REF4" -> "IEEE Std REF4") — return the input unchanged
    #      (1.x's round-trip guard).
    #   3. Nothing parses, a round-tripper renders plain, or the parse
    #      only canonicalizes FORM (e.g. em-dash year -> "--") — nil, so
    #      the caller uses the regex fallback, which preserves the
    #      original string (1.x's ParseError path).
    def pubid_parse(string)
      memo = Metanorma::Context.current.fetch(:isodoc_pubid_parse_memo) { {} }
      Metanorma::Context.current.synchronize(:isodoc_pubid_parse_memo) do
        return memo[string] if memo.key?(string)
      end
      result = pubid_parse_uncached(string)
      Metanorma::Context.current.synchronize(:isodoc_pubid_parse_memo) do
        memo[string] = result if memo.size < PUBID_PARSE_MEMO_MAX
      end
      result
    end

    # Lower-case anchor identifiers carrying an underscore or dot:
    # repository paths ("express/application_context_schema") and schema
    # attachment names ("action_schema.exp", "action_schema.html"). They are
    # internal anchors, not standard designations: no pubid flavor
    # round-trips them with annotation, and an unclaimed free-form slug
    # parses as an unchanged IANA identifier, so the flavor walk's verdict is
    # the input string itself. Recognising them before the walk skips all
    # registered flavor parsers per anchor (SRL part 41: 642 of 661
    # reference identifiers are anchors). A lower-case slug without an
    # underscore or dot (e.g. "iso/iec") is not an anchor and still walks the
    # flavors.
    ANCHOR_DOCID = /\A[a-z][a-z0-9_.\/-]*[._][a-z0-9_.\/-]*\z/

    def pubid_anchor_identifier?(string)
      string.is_a?(String) && string.valid_encoding? &&
        !string.end_with?("/") &&
        string.length <= Pubid::MAX_INPUT_LENGTH &&
        ANCHOR_DOCID.match?(string)
    end

    def pubid_parse_uncached(string)
      return string if pubid_anchor_identifier?(string)

      Pubid.eager_load_flavors!
      parsed_any = false
      plain_roundtrip = false
      canonicalized = false
      Pubid::Registry.flavors.each_value do |flavor|
        next unless flavor.respond_to?(:parse)

        begin
          parsed = flavor.parse(string)
          next if publisher_replaced?(string, parsed)

          parsed_any = true
          if parsed.to_s == string
            annotated = parsed.to_s(annotated: true)
            return annotated if annotated != parsed.to_s

            plain_roundtrip = true
          elsif dash_normalize(parsed.to_s) == dash_normalize(string)
            canonicalized = true
          end
        rescue StandardError
          next
        end
      end
      return string if parsed_any && !plain_roundtrip && !canonicalized

      nil
    end

    # Warm the pubid memo for a batch of identifiers in one flavor-major
    # pass. Each non-anchor string goes through exactly the flavor walk
    # {#pubid_parse_uncached} performs (same registry order, same result),
    # transposed so every flavor's grammar is loaded once for the whole
    # set: walking flavor-by-flavor per string thrashes parsanol's bounded
    # grammar-handle cache when a document carries many distinct
    # identifiers (SRL part 41: 594 schema-reference ids x 61 flavors).
    # Anchor identifiers ({#pubid_anchor_identifier?}) are memoized as
    # themselves without touching the registry.
    def pubid_parse_many(strings)
      strings = Array(strings).uniq
      strings.empty? and return

      context = Metanorma::Context.current
      memo = context.fetch(:isodoc_pubid_parse_memo) { {} }
      pending = strings.reject do |string|
        context.synchronize(:isodoc_pubid_parse_memo) { memo.key?(string) }
      end
      pending.empty? and return

      anchors, parse_pending = pending.partition do |string|
        pubid_anchor_identifier?(string)
      end
      state = {}
      unless parse_pending.empty?
        Pubid.eager_load_flavors!
        state = parse_pending.to_h do |string|
          [string, { parsed_any: false, plain_roundtrip: false,
                     canonicalized: false, annotated: nil, done: false }]
        end
        Pubid::Registry.flavors.each_value do |flavor|
          next unless flavor.respond_to?(:parse)

          state.each do |string, entry|
            next if entry[:done]

            begin
              parsed = flavor.parse(string)
              next if publisher_replaced?(string, parsed)

              entry[:parsed_any] = true
              if parsed.to_s == string
                annotated = parsed.to_s(annotated: true)
                if annotated != parsed.to_s
                  entry[:annotated] = annotated
                  entry[:done] = true
                else
                  entry[:plain_roundtrip] = true
                end
              elsif dash_normalize(parsed.to_s) == dash_normalize(string)
                entry[:canonicalized] = true
              end
            rescue StandardError
              next
            end
          end
        end
      end
      anchor_set = anchors.to_h { |string| [string, true] }
      context.synchronize(:isodoc_pubid_parse_memo) do
        pending.each do |string|
          next if memo.size >= PUBID_PARSE_MEMO_MAX

          memo[string] = if anchor_set.key?(string)
                           string
                         else
                           entry = state[string]
                           if entry[:annotated]
                             entry[:annotated]
                           elsif entry[:parsed_any] &&
                               !entry[:plain_roundtrip] &&
                               !entry[:canonicalized]
                             string
                           end
                         end
        end
      end
    end

    # Prefetch the pubid annotation of raw docidentifier strings: applies
    # the same guards and normalization {#std_docid_semantic} applies
    # before it can reach {#pubid_parse}, then warms the memo in one
    # {#pubid_parse_many} pass. Conversion is unaffected: the memoized
    # value is what the per-identifier call would have computed.
    def std_docid_semantic_prefetch(ids)
      strings = Array(ids).filter_map do |raw|
        std_docid_semantic_prefetch_id(raw)
      end
      pubid_parse_many(strings)
    end

    # The identifier {#std_docid_semantic} hands to {#pubid_parse}: nil
    # for the values it returns unchanged and for a converter that does
    # not annotate docidentifiers.
    def std_docid_semantic_prefetch_id(raw)
      annotate_docid?(raw) or return nil
      return nil if raw.nil? || raw.empty? || raw == "IEV" ||
        /^\[?\d+\]?$/.match?(raw)

      raw.gsub("\u00a0", " ").sub(/\A\[(.+)\]\Z/m, "\\1")
    end

    # Compare strings ignoring dash FORM (em-dash / double dash / single
    # dash), so a parse that only canonicalizes punctuation is not
    # mistaken for structure synthesis.
    def dash_normalize(string)
      string.tr("—", "-").gsub("--", "-")
    end

    # A parser that replaces the input's own leading publisher token
    # with its own (ASHRAE parsing "IETF 6281" as "ASHRAE Standard
    # 6281") has not parsed the identifier at all: keep trying, so the
    # identifier reaches the regex fallback rather than the
    # plain-string refusal
    def publisher_replaced?(string, parsed)
      own = string[/\A[A-Za-z][A-Za-z.-]*(?=\s)/] or return false
      parsed.to_s[/\A[A-Za-z][A-Za-z.-]*(?=\s)/] != own
    end

    # Regex-based fallback when Pubid::Registry cannot parse the id. Emits
    # the same generic class names that Pubid uses (publisher, docnumber,
    # part, year) so that flavors' `std_docid_span_classes` remaps work
    # uniformly across both the Pubid-parse path and this fallback.
    def std_docid_semantic_full(ident)
      ident
        .sub(/^([^0-9]+)(\p{Zs}|$)/, '<span class="publisher">\1</span>\2')
        .sub(/([0-9]+)/, '<span class="docnumber">\1</span>')
        .sub(/-([0-9]+)/, '-<span class="part">\1</span>')
        .sub(/:([0-9]{4})(?!\d)/, ':<span class="year">\1</span>')
    end

    # Default: pass through Pubid's generic class names unchanged. Flavors
    # override to remap (e.g. ISO -> "stdpublisher", IEEE -> "std_publisher").
    def std_docid_span_classes(id)
      id
    end

    def std_docid_semantic_restore_format(id, nbsp, bracket)
      if nbsp
        # The annotated identifier is a fragment, not a document; wrap it
        # for the Moxml parser and rebuild the fragment from the children.
        doc = Moxml.parse("<root>#{id}</root>", strict: false)
        doc.traverse do |n|
          n.text? or next
          n.replace(n.text.gsub(" ", "\u00a0"))
        end
        id = doc.root.children.map(&:to_xml).join
      end
      bracket ? "[#{id}]" : id
    end

    # Flavors opt in by overriding to return true. Default is off so that
    # downstream consumers of Metanorma::Presentation::XMLConvert that have not
    # explicitly opted in (ITU, NIST, OGC, ...) keep their current behaviour.
    def annotate_docid?(_id)
      false
    end
  end
end
end
