# frozen_string_literal: true

require "fileutils"

module Metanorma
  module Document
    class RenderingContract
      # Writes and checks the generated rendering-contract artifacts.
      # Paths are relative to the repository root so the task works from
      # any working directory.
      module Artifacts
        ROOT = File.expand_path("../../../..", __dir__)
        Ractor.make_shareable(ROOT)

        TYPESCRIPT_PATH = "frontend/src/types/rendering-contract.ts"
        RENDERING_SCHEMA_PATH = "data/schemas/rendering-contract.schema.json"
        SITE_BUNDLE_SCHEMA_PATH = "data/schemas/site-bundle.schema.json"

        module_function

        def files
          {
            TYPESCRIPT_PATH => RenderingContract.to_typescript,
            RENDERING_SCHEMA_PATH => RenderingContract.to_json_schema,
            SITE_BUNDLE_SCHEMA_PATH => SiteBundle.to_json_schema,
          }
        end

        def write!
          files.each do |relative, content|
            path = absolute(relative)
            FileUtils.mkdir_p(File.dirname(path))
            File.write(path, content)
          end
          files.keys
        end

        def stale
          files.filter_map do |relative, content|
            path = absolute(relative)
            relative unless File.file?(path) && File.read(path) == content
          end
        end

        def absolute(relative)
          File.join(ROOT, relative)
        end
      end
    end
  end
end
