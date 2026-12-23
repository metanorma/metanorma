# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class FmtDefinitionElement < Lutaml::Model::Serializable
          include RenderedDisplay

          attribute :id, :string
          attribute :semx, SemxElement, collection: true
          # IEEE puts the definition in paragraphs, designation included.
          attribute :p,
                    "Metanorma::Document::Components::Paragraphs::ParagraphBlock",
                    collection: true

          xml do
            element "fmt-definition"
            map_attribute "id", to: :id
            map_element "semx", to: :semx
            map_element "p", to: :p
          end
        end
      end
    end
  end
end
