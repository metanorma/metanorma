# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # A content-addressed static asset referenced by the bundle.
      class AssetRef < Lutaml::Model::Serializable
        attribute :path, :string
        attribute :kind, :string
        attribute :media_type, :string
        attribute :checksum, :string
        attribute :size, :integer
        attribute :immutable, :boolean, default: -> { false }
        attribute :preload, :boolean, default: -> { false }

        key_value do
          map "path", to: :path
          map "kind", to: :kind, render_nil: false
          map "media_type", to: :media_type, render_nil: false
          map "checksum", to: :checksum, render_nil: false
          map "size", to: :size, render_nil: false
          map "immutable", to: :immutable, render_default: true
          map "preload", to: :preload, render_default: true
        end
      end
    end
  end
end
