# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Metadata
      # The cover image list the metadata cleanups move from the
      # bibliographic record extension into <presentation-metadata>.
      class CoverpageImage < Lutaml::Model::Serializable
        class Image < Lutaml::Model::Serializable
          attribute :src, :string
          attribute :alt, :string

          xml do
            element "image"
            map_attribute "src", to: :src
            map_attribute "alt", to: :alt
          end
        end

        attribute :image, Image, collection: true

        xml do
          element "coverpage-image"
          map_element "image", to: :image
        end
      end
    end
  end
end
