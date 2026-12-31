# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Tables
        # Sequence of cells to be displayed as a row in a table.
        class TextTableRow < Lutaml::Model::Serializable
          attribute :id, :string
          attribute :anchor, :string
          attribute :semx_id, :string
          attribute :style, :string
          attribute :td, TextTableCell, collection: true
          attribute :th, HeaderTableCell, collection: true

          xml do
            element "tr"
            # A header cell can lead the row or stand between data cells.
            ordered
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "semx-id", to: :semx_id
            map_attribute "style", to: :style
            map_element "td", to: :td
            map_element "th", to: :th
          end

          json do
            map "td", to: :td
            map "th", to: :th
          end
        end
      end
    end
  end
end
