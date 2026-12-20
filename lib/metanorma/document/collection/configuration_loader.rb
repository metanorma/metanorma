# frozen_string_literal: true

require "json"
require "yaml"

module Metanorma
  module Document
    module Collection
      # Loads a static RenderingConfiguration from YAML, JSON or LML text
      # through the lutaml-model mappings. Unreadable, malformed or
      # unsupported input is reported as typed diagnostics rather than an
      # exception; callers decide whether to continue.
      class ConfigurationLoader
        FORMATS = {
          ".yaml" => "yaml",
          ".yml" => "yaml",
          ".json" => "json",
          ".lml" => "lml",
        }.freeze

        # Result of a configuration load: the parsed model (nil on failure),
        # the detected format and path, and typed diagnostics.
        class LoadResult < Lutaml::Model::Serializable
          attribute :configuration, RenderingConfiguration
          attribute :format, :string
          attribute :path, :string
          attribute :diagnostics, Diagnostic, collection: true,
                                              default: -> { [] }

          yaml do
            map "configuration", to: :configuration, render_nil: false
            map "format", to: :format, render_nil: false
            map "path", to: :path, render_nil: false
            map "diagnostics", to: :diagnostics, render_empty: true
          end

          json do
            map "configuration", to: :configuration, render_nil: false
            map "format", to: :format, render_nil: false
            map "path", to: :path, render_nil: false
            map "diagnostics", to: :diagnostics, render_empty: true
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
        end

        class << self
          def load_file(path, format: nil)
            path = path.to_s
            detected = format || format_for_path(path)
            if detected.nil?
              return failure(
                "unsupported_config_format",
                "Unsupported configuration format for '#{path}'",
                path,
                { "path" => path, "allowed" => FORMATS.keys },
              )
            end
            load(File.read(path), format: detected, path: path)
          rescue SystemCallError => e
            failure(
              "configuration_not_found",
              "Cannot read configuration '#{path}': #{e.message}",
              path,
              { "path" => path },
            )
          end

          def load(text, format: "yaml", path: nil)
            fmt = normalize_format(format)
            unless FORMATS.value?(fmt)
              return failure(
                "unsupported_config_format",
                "Unsupported configuration format '#{format}'",
                path.to_s,
                { "format" => format.to_s, "allowed" => FORMATS.values },
              )
            end

            configuration = parse(text.to_s, fmt)
            LoadResult.new(
              configuration: configuration,
              format: fmt,
              path: path,
              diagnostics: [],
            )
          rescue StandardError => e
            failure(
              "invalid_configuration",
              parse_error_message(fmt, path, e),
              path.to_s,
              parse_error_details(fmt, path, e),
            )
          end

          alias from_file load_file
          alias from_string load

          def format_for_path(path)
            FORMATS[File.extname(path.to_s).downcase]
          end

          private

          def normalize_format(format)
            return "yaml" if format.nil?

            name = format.to_s.downcase.delete_prefix(".")
            name == "yml" ? "yaml" : name
          end

          def parse(text, format)
            case format
            when "yaml" then RenderingConfiguration.from_yaml(text)
            when "json" then RenderingConfiguration.from_json(text)
            when "lml" then parse_lml(text)
            end
          end

          def parse_lml(text)
            require "lutaml/lml"
            require "lutaml/lml/format"
            RenderingConfiguration.from_lml(text)
          end

          def parse_error_message(format, path, error)
            location = path.to_s.empty? ? "" : " '#{path}'"
            "Cannot parse #{format} configuration#{location}: " \
              "#{error.class}: #{error.message}"
          end

          def parse_error_details(format, path, error)
            details = { "format" => format.to_s }
            details["path"] = path.to_s unless path.to_s.empty?
            add_error_position(details, error)
            details
          end

          def add_error_position(details, error)
            if defined?(Psych::SyntaxError) && error.is_a?(Psych::SyntaxError)
              details["line"] = error.line
              details["column"] = error.column
              return
            end
            match = error.message.to_s.match(/line (\d+).*?column (\d+)/)
            return unless match

            details["line"] = match[1].to_i
            details["column"] = match[2].to_i
          end

          def failure(code, message, subject, details)
            diagnostic = Diagnostic.new(
              code: code,
              severity: "error",
              message: message,
              subject: subject.to_s,
              details: details,
            )
            LoadResult.new(diagnostics: [diagnostic])
          end
        end
      end
    end
  end
end
