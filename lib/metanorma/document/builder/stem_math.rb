# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      # Single home for stem-expression to MathML conversion: the
      # notation map, the numeric AsciiMath short form and the MathML
      # cleanup applied to Plurimath's output. Shared by the serial
      # builder path and the parallel stem prewarmer.
      module StemMath
        # The math notations a source stem declares — the CoreModel labels the
        # input formats write (the AsciiDoc stem macros and block styles,
        # Markdown and LaTeX math) — as the stem type the document model
        # records and the notation Plurimath parses the expression in.
        MATH_NOTATIONS = {
          "stem" => %w(AsciiMath asciimath),
          "asciimath" => %w(AsciiMath asciimath),
          "latex" => %w(LaTeX latex),
          "latexmath" => %w(LaTeX latex),
        }.freeze

        MARKUP_MATH = /&lt;([^:>&]+:)?math(\s+[^>&]+)?&gt;|<([^:>&]+:)?math(\s+[^>&]+)?>/x

        # A numeric AsciiMath expression is its own MathML number.
        NUMERIC_MATH = /\A((\+|-)?\d*\.?\d+)([eE](\+|-){1}\d+)?\z/

        module_function

        # The cache key, stem type, notation, block flag and text for a
        # CoreModel stem node, or nil when the node is MathML markup,
        # unsupported notation, or kept as AsciiMath.
        def entry(node, keep_asciimath: false)
          label = if node.is_a?(::Ceradoc::CoreModel::StemElement)
                    node.stem_type.to_s.downcase
                  else
                    node.language.to_s.downcase
                  end
          text = node.content.to_s
          if text.empty? && node.is_a?(::Ceradoc::CoreModel::StemBlock) &&
              !Array(node.lines).empty?
            text = Array(node.lines).join("\n")
          end
          return nil if label == "mathml" || MARKUP_MATH.match?(text)

          stem_type, notation = MATH_NOTATIONS[label]
          return nil unless notation
          return nil if notation == "asciimath" && keep_asciimath

          block = node.is_a?(::Ceradoc::CoreModel::StemBlock) ? "true" : "false"
          [[notation, block, text], stem_type, notation, block, text]
        end

        def parse_fragment(notation:, block:, text:)
          parsed = ::Plurimath::Math.parse(text, notation)
          fragment(parsed, notation: notation, block: block, text: text)
        end

        # The MathML of a stem expression as the legacy math cleanup stores
        # it: the display attribute is dropped, the displaystyle kept in an
        # <mstyle> wrapper around the content (the MathML 3 shape the
        # published documents carry).
        def fragment(parsed, notation:, block:, text:)
          if notation == "asciimath" && NUMERIC_MATH.match?(text)
            return %(<math xmlns="http://www.w3.org/1998/Math/MathML" displaystyle="false"><mn>#{text}</mn></math>)
          end

          options = { display_style: block == "true" }
          if notation == "asciimath" && text.include?("unitsml")
            options[:unitsml] = { xml: true, multiplier: :space }
          end
          parsed.to_mathml(**options)
            .gsub(/ xml="http:\/\/www\.w3\.org\/XML\/1998\/namespace"/, "")
            .gsub(/ display="block"/, "")
            .gsub("<mo>&</mo>", "<mo/>")
            .gsub(/&(?!(?:amp|lt|gt|quot|apos|#\d+|#x\h+);)/, "&amp;")
            .sub(/\A<\?[^>]+\?>/, "")
        end
      end
    end
  end
end
