# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      # Splits the display text of a bibliographic cross reference into the
      # locality stacks the semantic XML carries ("clause 3.189", "Table 2",
      # "clause 3;and!clause 4"): the grammar of the legacy xref locality
      # cleanup.
      class Locality
        Result = Struct.new(:stacks, :text)

        CONN_REGEX_STR = "(?<conn>and|or|from|to)(?<custom>:[^!]+)?!".freeze

        LOCALITIES = "section|clause|part|paragraph|chapter|page|line|" \
          "table|annex|figure|example|note|formula|list|time|anchor|" \
          "locality:[^ \\t\\n\\r:,;=]+".freeze

        LOCALITY_REGEX_STR = <<~REGEXP.freeze
          ^((#{CONN_REGEX_STR})?
              (?<locality>#{LOCALITIES})(\\s+|=)
                 (?<ref>[^"][^ \\t\\n,:;-]*|"[^"]+")
                   (-(?<to>[^"][^ \\t\\n,:;-]*|"[^"]"))?|
            (?<locality2>whole|title|locality:[^ \\t\\n\\r:,;=]+))(?<punct>[,:;]?)\\s*
           (?<text>.*)$
        REGEXP

        LOCALITY_REGEX_VALUE_ONLY_STR = <<~REGEXP.freeze
          ^(?<conn0>(#{CONN_REGEX_STR}))
            (?!whole|title|locality:)
            (?<value>[^=,;:\\t\\n\\r]+)
            (?<punct>[,;\\t\\n\\r]|$)
        REGEXP

        LOCALITY_REGEX_STR_TRIPLEDASH = <<~REGEXP.freeze
          ^(?<locality>(#{CONN_REGEX_STR})?
              (#{LOCALITIES})(\\s+|=))
                 (?<ref>[^"][^ \\t\\n,:;-]*
                   -[^ \\t\\n,:;"-]+
                   -[^ \\t\\n,:;"]+)
            (?<text>[,:;]?\\s*
           .*)$
        REGEXP

        def self.to_regex(str)
          Regexp.new(str.gsub(/\s/, ""), Regexp::IGNORECASE | Regexp::MULTILINE)
        end

        LOCALITY_RE = to_regex(LOCALITY_REGEX_STR)
        LOCALITY_VALUE_ONLY_RE = to_regex(LOCALITY_REGEX_VALUE_ONLY_STR)
        LOCALITY_TRIPLEDASH_RE = to_regex(LOCALITY_REGEX_STR_TRIPLEDASH)

        def self.parse(text)
          new.parse(text.to_s)
        end

        def parse(text)
          stacks = []
          remaining = text
          stack = nil
          while (match = LOCALITY_RE.match(normalise(remaining)))
            stack ||= new_stack
            stacks << stack unless stacks.include?(stack)
            add_locality(stack, match)
            remaining = update_text(match)
            if match[:punct] == ";"
              stack = new_stack
            end
          end
          fill_connectives(stacks)
          Result.new(stacks, remaining)
        end

        private

        def new_stack
          Metanorma::Document::Relaton::LocalityStack.new
        end

        # A triple-dash ref ("1-2-3") is one reference, not a range.
        def normalise(text)
          match = LOCALITY_TRIPLEDASH_RE.match(text)
          match ? %(#{match[:locality]}"#{match[:ref]}"#{match[:text]}) : text
        end

        def update_text(match)
          text = match[:text]
          if match[:punct] == ";" && LOCALITY_VALUE_ONLY_RE.match?(text)
            text = text.sub(/\A(#{CONN_REGEX_STR})/, "\\1#{match[:locality]}=")
          end
          text
        end

        def add_locality(stack, match)
          if stack.locality.empty? && match[:conn]
            stack.connective = match[:conn]
            if match[:custom]
              stack.custom_connective = match[:custom].sub(/\A:/, "")
            end
          end
          locality = Metanorma::Document::Relaton::BibItemLocality.new(
            type: locality_label(match),
          )
          if (ref = match[:ref])
            locality.reference_from = strip_quotes(ref)
          end
          if (to = match[:to])
            locality.reference_to = strip_quotes(to)
          end
          stack.locality << locality
        end

        def locality_label(match)
          locality = match[:locality] || match[:locality2]
          locality.to_s.start_with?("locality:") ? locality : locality&.downcase
        end

        def strip_quotes(text)
          text.sub(/\A"/, "").sub(/"\z/, "")
        end

        def fill_connectives(stacks)
          return if stacks.size < 2

          stacks.each_with_index do |stack, index|
            next if stack.connective

            stack.connective = "and"
            following = stacks[index + 1]
            stack.connective = "from" if following && following.connective == "to"
          end
        end
      end
    end
  end
end
