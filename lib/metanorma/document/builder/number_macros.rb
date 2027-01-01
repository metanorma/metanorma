# frozen_string_literal: true

require "bigdecimal"

module Metanorma
  module Document
    class Builder
      # The `number:TARGET[attributes]` inline macro. The legacy front end
      # renders the macro as an inline MathML stem carrying the resolved
      # number-format hint (`<stem block="false" type="MathML">`), while
      # the AsciiDoc CoreModel leaves the macro as literal text. The
      # builder expands it where the document attributes (number
      # presentation defaults and profiles) are at hand. The text split
      # also resolves the `footnoteblock:[anchor]` macro (FootnoteBlocks).
      module NumberMacros
        INLINE_MACRO = /(?<![A-Za-z0-9_])(?:number:([^\s\[\]]+)\[([^\]]*)\]|footnoteblock:\[([^\]]*)\])/.freeze
        MATHML_NS = "http://www.w3.org/1998/Math/MathML".freeze

        private

        # The text of a text-content node: number macros inside it become
        # inline stems, footnoteblock macros inline footnotes, and
        # everything around them stays text.
        def macro_text(target, text)
          text = text.to_s
          if text.empty? || @monospace_depth.to_i.positive? ||
              @pseudocode_depth.to_i.positive? ||
              (!text.include?("number:") && !text.include?("footnoteblock:"))
            append(target, "#text", smart_text(text)) unless text.empty?
            return
          end

          position = 0
          text.scan(INLINE_MACRO) do
            match = Regexp.last_match
            before = text[position...match.begin(0)]
            append(target, "#text", smart_text(before)) unless before.empty?
            if match[3]
              append(target, "fn", footnote_block_fn(match[3]))
            else
              append(target, "stem",
                     number_macro_stem(match[1], match[2]))
            end
            position = match.end(0)
          end
          rest = text[position..].to_s
          append(target, "#text", smart_text(rest)) unless rest.empty?
        end

        def number_macro_stem(number_text, attrs)
          value = number_macro_value(number_text)
          fmt = number_macro_format(attrs, number_text)
          attr = fmt ? %( data-metanorma-numberformat=#{fmt.encode(xml: :attr)}) : ""
          mathml = %(<math xmlns="#{MATHML_NS}"><mn#{attr}>#{value.encode(xml: :text)}</mn></math>)
          math = math_model(mathml)
          apply_number_macro_format(math, fmt)
          C::Inline::StemInlineElement.new(
            block: "false", stem_type: "MathML", math: [math],
          )
        end

        # The semantic math cleanup stamps the document's number formula
        # on every <mn>; a number macro's own resolved format is
        # authoritative for its value.
        def apply_number_macro_format(math, fmt)
          each_model_descendant(math) do |node|
            next unless node.is_a?(Mml::V3::Mn)

            node.data_metanorma_numberformat = fmt
          end
        end

        # The format of a number macro: the document's number-presentation
        # defaults, overlaid by the named profile and the macro's own
        # attributes. A macro without attributes carries the defaults (or
        # `notation='basic'` when the document sets none), as the legacy
        # cleanup resolves the macro's `number-format="default"`.
        def number_macro_format(attrs, number_text)
          given = !attrs.to_s.strip.empty?
          pairs = number_macro_attribute_pairs(attrs)
          pairs["number_sign"] = "plus" if number_text.to_s.strip.start_with?("+")
          profile = pairs.delete("profile")
          resolved = numberfmt_default.to_h.dup
          if profile && !profile.to_s.empty?
            resolved = resolved.merge(numberfmt_profile(profile.to_s))
          end
          resolved = resolved.merge(pairs)
          resolved = resolved.reject { |_k, v| v.nil? || v.to_s == "nil" }
          resolved = { "notation" => "basic" } if resolved.empty? && !given
          return nil if resolved.empty?

          resolved.map { |k, v| "#{k}='#{decode_html(v)}'" }.join(",")
        end

        def numberfmt_profile(name)
          profiles = @numberfmt_profiles ||= begin
            attrs = @node&.attributes
            if attrs.respond_to?(:to_h)
              attrs.to_h.each_with_object({}) do |(key, value), out|
                match = /\Anumber-presentation-profile-(.*)\z/.match(key.to_s) or next
                out[match[1]] = parse_number_options(value.to_s)
              end
            else
              {}
            end
          end
          profiles[name] || {}
        end

        # The macro's bracketed attribute list (`notation=e,precision=4`,
        # `decimal=","`, `precision=nil`) as ordered key/value pairs.
        def number_macro_attribute_pairs(attrs)
          tokens = []
          buffer = +""
          quote = nil
          attrs.to_s.each_char do |char|
            if quote
              buffer << char
              quote = nil if char == quote
            elsif (char == '"' || char == "'") &&
                buffer.rstrip.end_with?("=")
              quote = char
              buffer << char
            elsif char == ","
              tokens << buffer
              buffer = +""
            else
              buffer << char
            end
          end
          tokens << buffer unless buffer.empty?
          tokens.each_with_object({}) do |token, out|
            key, value = token.strip.split("=", 2)
            next if value.nil?

            key = key.to_s.strip
            next if key.empty?

            out[key] = number_macro_unquote(value)
          end
        end

        def number_macro_unquote(value)
          text = value.to_s.strip
          if text.length >= 2 &&
              ((text.start_with?('"') && text.end_with?('"')) ||
               (text.start_with?("'") && text.end_with?("'")))
            return text[1...-1]
          end
          text
        end

        # The value emitted into <mn> is canonical positional decimal: the
        # exponent form is a rendering decision driven by the number-format
        # attributes, not baked into the semantic content.
        def number_macro_value(text)
          case text.to_s.strip
          when /^0[xX]([0-9A-Fa-f.]+)$/
            number_macro_parse_base(Regexp.last_match(1), 16)
          when /^0[bB]([01.]+)$/
            number_macro_parse_base(Regexp.last_match(1), 2)
          when /^0[oO]([0-7.]+)$/
            number_macro_parse_base(Regexp.last_match(1), 8)
          when /\A([-+]?)([0-9]+)(?:\.([0-9]+))?[eE]([+-]?[0-9]+)\z/
            number_macro_expand_exponent(Regexp.last_match(1),
                                         Regexp.last_match(2),
                                         Regexp.last_match(3),
                                         Regexp.last_match(4).to_i)
          when /\A[-+]?[0-9]+(\.[0-9]+)?\z/
            text.to_s.strip.delete_prefix("+")
          else
            BigDecimal(text.to_s.strip).to_s("F").sub(/\.0\z/, "")
          end
        end

        def number_macro_parse_base(num_str, base)
          integer_part, fractional_part = num_str.split(".", 2)
          int_value = (integer_part || "0").to_i(base)
          if fractional_part.nil? || fractional_part.empty?
            return int_value.to_s
          end

          frac_value = fractional_part.chars.each_with_index.sum do |digit, index|
            BigDecimal(digit.to_i(base).to_s) /
              BigDecimal((base**(index + 1)).to_s)
          end
          (BigDecimal(int_value.to_s) + frac_value).to_s("F")
        end

        # 1.2300e1 -> 12.300: every written mantissa digit survives the
        # shift. An expansion that leaves no fraction (1.0e19) cannot
        # express its significant digits positionally; the exact value is
        # emitted.
        def number_macro_expand_exponent(sign, integer, fraction, exponent)
          digits = integer + (fraction || "")
          point = integer.length + exponent
          expanded = if point <= 0
                       "0.#{'0' * -point}#{digits}"
                     elsif point >= digits.length
                       digits + ("0" * (point - digits.length))
                     else
                       "#{digits[0...point]}.#{digits[point..]}"
                     end
          sign == "-" ? "-#{expanded}" : expanded
        end
      end
    end
  end
end
