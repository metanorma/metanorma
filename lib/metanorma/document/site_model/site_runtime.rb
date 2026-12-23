# frozen_string_literal: true

require "json"

module Metanorma
  module Document
    class SiteModel
      # Build artifacts of the Vue site runtime. The runtime is built from
      # `frontend/` by `rake site_runtime:build` and committed under
      # `data/site_runtime` so emitted `site-spa` sites never need Node at
      # build time. The manifest is a versioned model describing the entry
      # script, stylesheet, sizes and checksums of the emitted assets.
      module SiteRuntime
        DIRECTORY = File.expand_path("../../../../data/site_runtime", __dir__)
        Ractor.make_shareable(DIRECTORY)
        MANIFEST_NAME = "manifest.json"
        OUTPUT_PREFIX = "assets"

        # One checked-in runtime build file.
        class Asset < Lutaml::Model::Serializable
          attribute :path, :string
          attribute :media_type, :string
          attribute :size, :integer
          attribute :checksum, :string

          key_value do
            map "path", to: :path
            map "media_type", to: :media_type, render_nil: false
            map "size", to: :size, render_nil: false
            map "checksum", to: :checksum, render_nil: false
          end
        end

        # Manifest of the checked-in site runtime build.
        class Manifest < Lutaml::Model::Serializable
          attribute :schema_version, :string
          attribute :contract_version, :string
          attribute :entry, :string
          attribute :stylesheet, :string
          attribute :assets, Asset, collection: true, default: -> { [] }

          key_value do
            map "schema_version", to: :schema_version
            map "contract_version", to: :contract_version
            map "entry", to: :entry
            map "stylesheet", to: :stylesheet
            map "assets", to: :assets, render_empty: true
          end
        end

        module_function

        def directory
          DIRECTORY
        end

        def manifest_path(target = directory)
          File.join(target.to_s, MANIFEST_NAME)
        end

        def available?(target = directory)
          !manifest(target).nil?
        end

        # Reads and validates the manifest. Returns nil when the manifest is
        # missing, unparseable or incompatible with the bundled contract.
        def manifest(target = directory)
          path = manifest_path(target)
          return nil unless File.file?(path)

          parsed = Manifest.from_json(File.read(path))
          return nil unless compatible?(parsed)

          parsed
        rescue StandardError
          nil
        end

        def compatible?(manifest)
          return false if manifest.nil?

          report = SiteBundle::Compatibility.check(
            manifest,
            runtime_contract_version: SiteBundle::CONTRACT_VERSION,
            runtime_schema_version: SiteBundle::SCHEMA_VERSION,
          )
          report.compatible?
        end

        # Emitted files for the checked-in runtime, prefixed to the site's
        # `assets/` directory. Returns an empty array when no valid runtime
        # is available or when asset checksums do not match the manifest.
        def files(target = directory)
          manifest = manifest(target)
          return [] if manifest.nil?

          manifest.assets.filter_map do |asset|
            runtime_file(target, asset)
          end
        end

        def runtime_file(target, asset)
          relative = asset.path.to_s
          return nil unless FileWriter.safe?(relative)

          path = File.join(target.to_s, relative)
          return nil unless File.file?(path)

          content = File.binread(path)
          return nil unless RenderHelpers.checksum(content) == asset.checksum.to_s

          RenderHelpers.file("#{OUTPUT_PREFIX}/#{relative}", content,
                             asset.media_type)
        end

        def build_manifest(target = directory)
          assets = %w[app.iife.js app.css].filter_map do |name|
            path = File.join(target.to_s, name)
            next unless File.file?(path)

            content = File.binread(path)
            Asset.new(
              path: name,
              media_type: RenderHelpers.media_type_for(name),
              size: content.bytesize,
              checksum: RenderHelpers.checksum(content),
            )
          end
          Manifest.new(
            schema_version: SiteBundle::SCHEMA_VERSION,
            contract_version: SiteBundle::CONTRACT_VERSION,
            entry: "app.iife.js",
            stylesheet: "app.css",
            assets: assets,
          )
        end
      end
    end
  end
end
