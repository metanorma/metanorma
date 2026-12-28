# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Sections
      class Colophon < Lutaml::Model::Serializable
        attribute :clause, ClauseSection, collection: true
        attribute :table, Metanorma::Document::Components::Tables::TableBlock,
                  collection: true
        attribute :figure,
                  Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
                  collection: true

        xml do
          element "colophon"
          ordered
          map_element "clause", to: :clause
          map_element "table", to: :table
          map_element "figure", to: :figure
        end
      end
    end
  end
end
