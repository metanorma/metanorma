# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class TtElement < Lutaml::Model::Serializable
          attribute :text, :string, collection: true
          attribute :semx, "Metanorma::Document::Components::Inline::SemxElement",
                    collection: true
          # Emphasis and scripts inside monospace text (a URI template
          # with an italic placeholder).
          attribute :em, "Metanorma::Document::Components::Inline::EmRawElement",
                    collection: true
          attribute :strong,
                    "Metanorma::Document::Components::Inline::StrongRawElement",
                    collection: true
          attribute :sub, "Metanorma::Document::Components::Inline::SubElement",
                    collection: true
          attribute :sup, "Metanorma::Document::Components::Inline::SupElement",
                    collection: true

          xml do
            element "tt"
            mixed_content
            map_content to: :text
            map_element "semx", to: :semx
            map_element "em", to: :em
            map_element "strong", to: :strong
            map_element "sub", to: :sub
            map_element "sup", to: :sup
          end
        end
      end
    end
  end
end
