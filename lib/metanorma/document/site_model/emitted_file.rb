# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Payload of one SPA route data chunk. The chunk carries the route plus
      # the full view entries rendered for it; it is derived from the same
      # SiteModel the static serializer renders.
      class RouteChunk < Lutaml::Model::Serializable
        attribute :route, Route
        attribute :entries, ViewEntry, collection: true, default: -> { [] }

        key_value do
          map "route", to: :route
          map "entries", to: :entries, render_empty: true
        end
      end

      # Manifest of the static assets emitted or referenced by a site output.
      class AssetManifest < Lutaml::Model::Serializable
        attribute :assets, SiteBundle::AssetRef, collection: true,
                                                 default: -> { [] }

        key_value do
          map "assets", to: :assets, render_empty: true
        end
      end

      # One file emitted by a site serializer. Content is held in memory;
      # FileWriter writes it to an explicit consumer destination.
      class EmittedFile < Lutaml::Model::Serializable
        attribute :path, :string
        attribute :media_type, :string
        attribute :content, :string
        attribute :checksum, :string

        key_value do
          map "path", to: :path
          map "media_type", to: :media_type, render_nil: false
          map "content", to: :content, render_nil: false
          map "checksum", to: :checksum, render_nil: false
        end
      end

      # Result of running a site serializer: emitted files plus typed
      # diagnostics. On error no files are emitted.
      class EmitResult < Lutaml::Model::Serializable
        attribute :files, EmittedFile, collection: true, default: -> { [] }
        attribute :diagnostics, Collection::Diagnostic, collection: true,
                                                        default: -> { [] }
        attribute :bundle, SiteBundle

        key_value do
          map "files", to: :files, render_empty: true
          map "diagnostics", to: :diagnostics, render_empty: true
          map "bundle", to: :bundle, render_nil: false
        end

        def valid?
          diagnostics.none?(&:error?)
        end

        def errors
          diagnostics.select(&:error?)
        end

        def error_codes
          errors.map(&:code)
        end

        def paths
          files.map(&:path)
        end

        def file(path)
          files.find { |file| file.path == path }
        end

        def html_files
          files.select { |file| file.media_type.to_s.start_with?("text/html") }
        end
      end
    end
  end
end
