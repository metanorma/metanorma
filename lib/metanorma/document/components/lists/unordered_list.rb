# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Lists
        # Unordered list block.
        class UnorderedList < List
          attribute :id, :string
          attribute :semx_id, :string
          attribute :original_id, :string
          attribute :type, :string
          attribute :nobullet, :boolean
          attribute :spacing, :string
          attribute :indent, :string
          attribute :bare, :boolean
          attribute :json_type, :string
          attribute :fmt_ul, "Metanorma::Document::Components::Lists::FmtUlElement"

          def json_type
            "ul"
          end

          json do
            map "type", to: :json_type
            map "id", to: :id
            map "listitem", to: :listitem
          end

          xml do
            element "ul"
            ordered
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "semx-id", to: :semx_id
            map_attribute "original-id", to: :original_id
            map_attribute "type", to: :type
            map_attribute "nobullet", to: :nobullet
            map_attribute "spacing", to: :spacing
            map_attribute "indent", to: :indent
            map_attribute "bare", to: :bare
            map_element "fmt-ul", to: :fmt_ul
          end
        end
      end
    end
  end
end
