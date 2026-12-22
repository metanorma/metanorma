# frozen_string_literal: true

require "pathname"
require "yaml"

module Metanorma
  module Document
    module Collection
      # Lowers a legacy Metanorma collection manifest (`collection.yml`) into
      # the document references and collection metadata that the manifest
      # adapter contributes to the collection graph.
      #
      # Two docref shapes are used in the wild:
      #
      # - classic `manifest.docref[].file` entries (BIPM SI Brochure): a file
      #   may itself be a nested collection manifest, which is lowered
      #   recursively;
      # - tree-shaped `manifest.docref[].docref[].fileref` entries (ISO 10303):
      #   `attachment: true` leaves are attachments and are not documents of
      #   the collection graph.
      class LegacyCollectionManifest
        MAX_DEPTH = 4
        DOC_EXTENSIONS = %w[.adoc .asciidoc .ad].freeze
        MANIFEST_EXTENSIONS = %w[.yml .yaml].freeze

        attr_reader :root, :manifest_path

        def initialize(root:, manifest_path:)
          @root = File.expand_path(root.to_s)
          @manifest_path = File.expand_path(manifest_path.to_s)
        end

        def lower
          @documents = []
          @diagnostics = []
          metadata = load_manifest(manifest_path, 0, {})
          {
            documents: @documents,
            metadata: metadata || {},
            diagnostics: @diagnostics,
          }
        end

        private

        def load_manifest(path, depth, seen)
          if depth > MAX_DEPTH
            @diagnostics << diagnostic(
              "legacy_manifest_too_deep",
              "Legacy collection manifest '#{path}' is nested more than " \
              "#{MAX_DEPTH} levels deep",
              path,
            )
            return nil
          end
          return nil if seen[path]

          seen[path] = true
          data = YAML.safe_load_file(path, aliases: true)
          return nil unless data.is_a?(Hash)

          manifest = data["manifest"].is_a?(Hash) ? data["manifest"] : {}
          refs = manifest["docref"]
          if refs.is_a?(Array)
            collect_refs(refs, File.dirname(path), depth, seen)
          end
          depth.zero? ? metadata_for(data, path) : nil
        rescue SystemCallError, Psych::Exception => e
          @diagnostics << diagnostic(
            "legacy_manifest_error",
            "Cannot read legacy collection manifest '#{path}': #{e.message}",
            path,
          )
          nil
        end

        def collect_refs(refs, directory, depth, seen)
          refs.each do |ref|
            next unless ref.is_a?(Hash)

            file = ref["file"] || ref["fileref"]
            handle_reference(ref, file.to_s.strip, directory, depth,
                             seen) unless file.to_s.strip.empty?
            nested = ref["docref"]
            collect_refs(nested, directory, depth, seen) if nested.is_a?(Array)
          end
        end

        def handle_reference(ref, file, directory, depth, seen)
          return if attachment?(ref)

          absolute = File.expand_path(file, directory)
          relative = root_relative(absolute)
          if relative.nil?
            @diagnostics << diagnostic(
              "unsafe_legacy_docref",
              "Legacy collection docref '#{file}' escapes the source root",
              file,
            )
            return
          end

          extension = File.extname(file).downcase
          if MANIFEST_EXTENSIONS.include?(extension)
            load_manifest(absolute, depth + 1, seen)
          elsif DOC_EXTENSIONS.include?(extension)
            add_document(relative, ref)
          else
            @diagnostics << diagnostic(
              "unsupported_legacy_docref",
              "Legacy collection docref '#{file}' is not an AsciiDoc " \
              "document or collection manifest; skipped",
              file,
              severity: "warning",
            )
          end
        end

        def attachment?(ref)
          value = ref["attachment"]
          value == true || value.to_s == "true"
        end

        def add_document(relative, ref)
          return if @documents.any? { |doc| doc[:relative] == relative }

          unless File.file?(File.expand_path(relative, root))
            @diagnostics << diagnostic(
              "missing_legacy_document",
              "Legacy collection document '#{relative}' was not found",
              relative,
            )
            return
          end

          identifier = ref["identifier"]
          identifier = ref["docid"] if identifier.to_s.strip.empty?
          title = ref["title"].to_s.strip
          @documents << {
            relative: relative,
            identifier: identifier.to_s.strip.empty? ? nil : identifier.to_s,
            title: title.empty? ? nil : title,
          }
        end

        def metadata_for(data, path)
          manifest = data["manifest"].is_a?(Hash) ? data["manifest"] : {}
          metadata = {}
          relative = root_relative(path)
          metadata["legacy_manifest"] = relative unless relative.nil?
          %w[title level].each do |key|
            value = manifest[key].to_s.strip
            metadata[key] = value unless value.empty?
          end
          metadata["sectionsplit"] = true if manifest["sectionsplit"] == true
          metadata["bibdata"] = data["bibdata"] if data["bibdata"].is_a?(Hash)
          coverpage = data["coverpage"].to_s.strip
          unless coverpage.empty?
            resolved = File.expand_path(coverpage, File.dirname(path))
            metadata["coverpage"] = root_relative(resolved) || coverpage
          end
          %w[prefatory-content prefatory_content].each do |key|
            value = data[key].to_s
            metadata["prefatory_content"] ||= value unless value.strip.empty?
          end
          %w[final-content final_content].each do |key|
            value = data[key].to_s
            metadata["final_content"] ||= value unless value.strip.empty?
          end
          value = data["output_folder"].to_s.strip
          metadata["output_folder"] = value unless value.empty?
          %w[format formats].each do |key|
            metadata["formats"] ||= Array(data[key]).map(&:to_s) if data[key]
          end
          if data["directives"]
            metadata["directives"] = Array(data["directives"]).map(&:to_s)
          end
          metadata
        end

        def root_relative(absolute)
          path = Pathname.new(File.expand_path(absolute.to_s))
          root_path = Pathname.new(root)
          unless path == root_path ||
              path.to_s.start_with?("#{root}#{File::SEPARATOR}")
            return nil
          end

          relative = path.relative_path_from(root_path).to_s
          return nil if relative == "."

          relative.tr("\\", "/")
        end

        def diagnostic(code, message, subject, severity: "error")
          Diagnostic.new(
            code: code,
            severity: severity,
            message: message,
            subject: subject.to_s,
            details: {
              "adapter" => "manifest",
              "legacy_manifest" => manifest_path,
            },
          )
        end
      end
    end
  end
end
