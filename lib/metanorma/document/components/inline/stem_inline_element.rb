# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        # Semantic `<stem>` element carrying canonical math content.
        # The `math` attribute contains `SemanticMathElement` instances
        # — the canonical form (decimal periods, no locale separators).
        # For the rendered form, see `FmtStemElement`.
        # A stem can also hold its source directly as text
        # (`<stem type="AsciiMath">x+1</stem>`); `text` keeps those runs
        # so to_xml writes them back.
        class StemInlineElement < Lutaml::Model::Serializable
          attribute :id, :string
          attribute :block, :string
          attribute :stem_type, :string
          attribute :text, :string, collection: true
          attribute :asciimath, AsciimathElement, collection: true
          attribute :math, "Metanorma::Document::Components::Inline::SemanticMathElement", collection: true
          attribute :latexmath, TextElements::LatexmathElement, collection: true

          xml do
            element "stem"
            map_content to: :text
            map_attribute "id", to: :id
            map_attribute "block", to: :block
            map_attribute "type", to: :stem_type
            map_element "math", to: :math
            map_element "asciimath", to: :asciimath
            map_element "latexmath", to: :latexmath
          end
        end
      end
    end
  end
end
