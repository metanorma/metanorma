# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Resolved PDF profile: the XSLT stylesheet (for example
      # data/pdfa/pdfa.xsl) and its provenance that a `pdf` output uses to
      # render its publications. Produced by ProfileResolver for a profile
      # reference of kind "pdf".
      class PdfProfile < Lutaml::Model::Serializable
        PDF_MEDIA_TYPE = "application/xslt+xml"

        attribute :name, :string
        attribute :kind, :string, default: "pdf"
        attribute :source, :string
        attribute :path, :string
        attribute :checksum, :string
        attribute :media_type, :string, default: PDF_MEDIA_TYPE
        attribute :size, :integer

        yaml do
          map "name", to: :name
          map "kind", to: :kind
          map "source", to: :source
          map "path", to: :path
          map "checksum", to: :checksum
          map "media_type", to: :media_type
          map "size", to: :size
        end

        json do
          map "name", to: :name
          map "kind", to: :kind
          map "source", to: :source
          map "path", to: :path
          map "checksum", to: :checksum
          map "media_type", to: :media_type
          map "size", to: :size
        end
      end
    end
  end
end
