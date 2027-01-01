# frozen_string_literal: true

require "base64"
require "lutaml/model"

module Metanorma
  class Compile
    class Contract < ::Lutaml::Model::Serializable
      # One artifact produced by a contract compile: its requested
      # format, logical file name, media type, domain semantics, the bytes
      # themselves, size and digest, and (for XML artifacts) the typed
      # Metanorma document model parsed lazily from the content.
      #
      # Wire serialization encodes +content+ as base64 in JSON/YAML/hash
      # form so binary artifacts (PDF, DOCX, MKO) round-trip byte-for-byte.
      class Artifact < ::Lutaml::Model::Serializable
        attribute :format, :string
        attribute :name, :string
        attribute :media_type, :string
        attribute :semantics, :string
        attribute :model_flavor, :string
        attribute :content, :string
        attribute :size, :integer
        attribute :digest, :string
        attribute :digest_algorithm, :string, default: -> { "sha256" }

        key_value do
          map "format", to: :format
          map "name", to: :name
          map "media_type", to: :media_type
          map "semantics", to: :semantics
          map "model_flavor", to: :model_flavor, render_nil: false
          map "content", to: :content,
                         with: { from: :content_from_base64,
                                 to: :content_to_base64 }
          map "size", to: :size
          map "digest", to: :digest
          map "digest_algorithm", to: :digest_algorithm
        end

        # The artifact bytes (alias of +content+).
        def bytes
          content
        end

        # The typed Metanorma document model carried by a semantic or
        # presentation XML artifact, parsed on first access and memoized.
        # nil for artifacts with no document model representation.
        def model
          return @model if defined?(@model)

          @model = if model_flavor && content
                     document_model_class.from_xml(content)
                   end
        end

        def document_model
          model
        end

        def content_to_base64(model, doc)
          doc["content"] = Base64.strict_encode64(model.content.to_s)
        end

        def content_from_base64(model, value)
          model.content = if value.nil?
                            nil
                          else
                            Base64.strict_decode64(value.to_s)
                              .force_encoding(Encoding::BINARY)
                          end
        end

        private

        def document_model_class
          require_relative "../../mirror/output/pipeline"
          Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
            .flavor_class(model_flavor)
        end
      end
    end
  end
end
