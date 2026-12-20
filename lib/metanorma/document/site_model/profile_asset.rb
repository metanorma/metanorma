# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel < Lutaml::Model::Serializable
      # One profile asset (logo, stylesheet, social image, font) emitted with
      # the site. Content is not serialized; serializers emit it from the
      # model. `source_ref` records the path as declared in the profile.
      class ProfileAsset < Lutaml::Model::Serializable
        attribute :path, :string
        attribute :source_ref, :string
        attribute :role, :string
        attribute :media_type, :string
        attribute :checksum, :string
        attribute :size, :integer
        attribute :content, :string

        key_value do
          map "path", to: :path
          map "source_ref", to: :source_ref, render_nil: false
          map "role", to: :role, render_nil: false
          map "media_type", to: :media_type, render_nil: false
          map "checksum", to: :checksum, render_nil: false
          map "size", to: :size, render_nil: false
        end
      end
    end
  end
end
