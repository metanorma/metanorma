# frozen_string_literal: true

require "json"
require "yaml"

module Metanorma
  module Document
    module Collection
      # Loads a runtime-independent transform declaration file (YAML/JSON),
      # returning a typed TransformDefinition plus diagnostics. No evaluation
      # or code loading happens here.
      class TransformLoader
        FORMATS = {
          ".yaml" => "yaml",
          ".yml" => "yaml",
          ".json" => "json",
        }.freeze

        class LoadResult < Lutaml::Model::Serializable
          attribute :definition, TransformDefinition
          attribute :format, :string
          attribute :path, :string
          attribute :diagnostics, Diagnostic, collection: true,
                                              default: -> { [] }

          yaml do
            map "definition", to: :definition, render_nil: false
            map "format", to: :format
            map "path", to: :path
            map "diagnostics", to: :diagnostics
          end

          json do
            map "definition", to: :definition, render_nil: false
            map "format", to: :format
            map "path", to: :path
            map "diagnostics", to: :diagnostics
          end

          def valid?
            diagnostics.none?(&:error?)
          end

          def errors
            diagnostics.select(&:error?)
          end
        end

        class << self
          def load_file(path, format: nil)
            path = path.to_s
            detected = format || format_for_path(path)
            if detected.nil?
              return failure("unsupported_transform_format",
                             "Unsupported transform format for '#{path}'",
                             path, { "path" => path,
                                     "allowed" => FORMATS.keys })
            end
            load(File.read(path), format: detected, path: path)
          rescue SystemCallError => e
            failure("transform_not_found",
                    "Cannot read transform '#{path}': #{e.message}",
                    path, { "path" => path })
          end

          def load(text, format: "yaml", path: nil)
            format = normalize_format(format)
            unless FORMATS.value?(format)
              return failure("unsupported_transform_format",
                             "Unsupported transform format '#{format}'",
                             path.to_s, { "format" => format.to_s })
            end
            definition = parse(text.to_s, format)
            diagnostics = definition.validate.diagnostics.dup
            LoadResult.new(definition: definition, format: format,
                           path: path.to_s, diagnostics: diagnostics)
          rescue StandardError => e
            failure("invalid_transform",
                    "Cannot parse transform#{" '#{path}'" unless path.to_s.empty?}: " \
                    "#{e.class}: #{e.message}",
                    path.to_s)
          end

          alias from_file load_file
          alias from_string load

          def format_for_path(path)
            FORMATS[File.extname(path.to_s).downcase]
          end

          private

          def normalize_format(format)
            value = format.to_s.downcase.delete_prefix(".")
            value == "yml" ? "yaml" : value
          end

          def parse(text, format)
            format == "json" ? TransformDefinition.from_json(text) : TransformDefinition.from_yaml(text)
          end

          def failure(code, message, path, details = {})
            LoadResult.new(
              definition: nil,
              path: path.to_s,
              diagnostics: [Diagnostic.new(
                code: code,
                severity: "error",
                message: message,
                subject: path.to_s,
                details: details,
              )],
            )
          end
        end
      end
    end
  end
end
