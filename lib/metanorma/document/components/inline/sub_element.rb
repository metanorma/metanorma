# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class SubElement < Lutaml::Model::Serializable
          attribute :content, :string, collection: true
          attribute :sub, SubElement, collection: true
          # Emphasis inside a subscript, as in "HRC<sub><em>i</em></sub>".
          attribute :em, EmRawElement, collection: true
          attribute :strong, StrongRawElement, collection: true
          # Math in a sub or superscript, as in "L<sub>e,λ</sub>".
          attribute :stem, "Metanorma::Document::Components::Inline::StemInlineElement",
                    collection: true
          attribute :fmt_stem, "Metanorma::Document::Components::Inline::FmtStemElement",
                    collection: true
          xml do
            element "sub"
            mixed_content
            map_content to: :content
            map_element "sub", to: :sub
            map_element "em", to: :em
            map_element "strong", to: :strong
            map_element "stem", to: :stem
            map_element "fmt-stem", to: :fmt_stem
          end
        end
      end
    end
  end
end
