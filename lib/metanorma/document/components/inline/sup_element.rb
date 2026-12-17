# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class SupElement < Lutaml::Model::Serializable
          attribute :text, :string, collection: true
          attribute :semx, "Metanorma::Document::Components::Inline::SemxElement",
                    collection: true
          attribute :span, "Metanorma::Document::Components::Inline::SpanElement",
                    collection: true
          attribute :fmt_xref, "Metanorma::Document::Components::Inline::FmtXrefElement",
                    collection: true
          attribute :em, "Metanorma::Document::Components::Inline::EmRawElement",
                    collection: true
          attribute :strong,
                    "Metanorma::Document::Components::Inline::StrongRawElement",
                    collection: true
          # Math, as in SubElement.
          attribute :stem, "Metanorma::Document::Components::Inline::StemInlineElement",
                    collection: true
          attribute :fmt_stem, "Metanorma::Document::Components::Inline::FmtStemElement",
                    collection: true

          xml do
            element "sup"
            mixed_content
            map_content to: :text
            map_element "semx", to: :semx
            map_element "span", to: :span
            map_element "fmt-xref", to: :fmt_xref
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
