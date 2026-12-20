# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # One file referenced by a resolved profile (logo, stylesheet, social
      # image). Content is held in memory for the site serializers; the
      # output path is assigned by the SiteModel builder.
      class ProfileAsset < Lutaml::Model::Serializable
        attribute :reference, :string
        attribute :role, :string
        attribute :source_path, :string
        attribute :media_type, :string
        attribute :content, :string
        attribute :checksum, :string
        attribute :size, :integer

        yaml do
          map "reference", to: :reference
          map "role", to: :role
          map "media_type", to: :media_type
          map "checksum", to: :checksum
          map "size", to: :size
        end

        json do
          map "reference", to: :reference
          map "role", to: :role
          map "media_type", to: :media_type
          map "checksum", to: :checksum
          map "size", to: :size
        end
      end
    end
  end
end
