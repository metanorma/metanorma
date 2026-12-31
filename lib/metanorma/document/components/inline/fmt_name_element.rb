# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class FmtNameElement < Lutaml::Model::Serializable
          include RenderedDisplay

          attribute :id, :string
          attribute :language, :string
          attribute :em, EmRawElement, collection: true
          attribute :text, :string, collection: true
          attribute :span, SpanElement, collection: true
          attribute :semx, SemxElement, collection: true
          attribute :stem, StemInlineElement, collection: true
          attribute :fmt_stem, "Metanorma::Document::Components::Inline::FmtStemElement",
                    collection: true

          xml do
            element "fmt-name"
            mixed_content
            map_attribute "id", to: :id
            map_attribute "language", to: :language
            map_element "em", to: :em
            map_content to: :text
            map_element "span", to: :span
            map_element "semx", to: :semx
            map_element "stem", to: :stem
            map_element "fmt-stem", to: :fmt_stem
          end
        end
      end
    end
  end
end
