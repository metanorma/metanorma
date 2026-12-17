# frozen_string_literal: true

require "digest"
require "json"
require "yaml"

module Metanorma
  module Document
    module Collection
      # Loads a static site or theme profile from YAML or JSON through the
      # lutaml-model mappings. Malformed, unsupported, non-data or unknown-key
      # input comes back as typed diagnostics rather than an exception.
      class ProfileLoader
        FORMATS = {
          ".yaml" => "yaml",
          ".yml" => "yaml",
          ".json" => "json",
        }.freeze
        KINDS = %w[site theme].freeze
        DATA_TYPES = [
          String, Integer, Float, TrueClass, FalseClass, NilClass
        ].freeze
        FORBIDDEN_CODE_KEYS = %w[
          scripts build_scripts renderer renderers code hooks plugins script
          command commands exec require load eval
        ].freeze
        FORBIDDEN_ROOT_KEYS = %w[
          nav navigation menu toc order documents pages
        ].freeze
        CODE_MARKERS = ["!ruby/", "<%", "{{", "{%"].freeze

        # Result of loading one profile file.
        class LoadResult
          attr_reader :profile, :kind, :format, :path, :diagnostics

          def initialize(profile: nil, kind: nil, format: nil, path: nil,
                         diagnostics: [])
            @profile = profile
            @kind = kind
            @format = format
            @path = path
            @diagnostics = diagnostics || []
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
          def load_file(path, kind: "site", format: nil)
            path = path.to_s
            detected = normalize_format(format || format_for_path(path))
            if detected.nil?
              return failure(
                "unsupported_profile_format",
                "Unsupported profile format for '#{path}'",
                path,
                { "path" => path, "allowed" => FORMATS.keys },
                kind: kind, format: format, path: path,
              )
            end

            text = File.read(path, encoding: "UTF-8")
            result = load(text, kind: kind, format: detected, path: path)
            attach_source(result.profile, path, text) if result.profile
            result
          rescue SystemCallError => e
            failure(
              "profile_not_found",
              "Cannot read profile '#{path}': #{e.message}",
              path,
              { "path" => path },
              kind: kind, format: format, path: path,
            )
          end

          def load(text, kind: "site", format: "yaml", path: nil)
            kind_name = normalize_kind(kind)
            if kind_name.nil?
              return failure(
                "invalid_profile_kind",
                "Unknown profile kind '#{kind}'",
                path.to_s,
                { "kind" => kind.to_s, "allowed" => KINDS },
                kind: kind.to_s, path: path,
              )
            end
            detected = normalize_format(format)
            if detected.nil? || !FORMATS.value?(detected)
              return failure(
                "unsupported_profile_format",
                "Unsupported profile format '#{format}'",
                path.to_s,
                { "format" => format.to_s, "allowed" => FORMATS.values },
                kind: kind_name, format: format.to_s, path: path,
              )
            end

            raw = parse_plain(text.to_s, detected)
            diagnostics = data_only_diagnostics(raw, text.to_s)
            diagnostics.concat(unknown_key_diagnostics(raw, model_class(kind_name)))
            return failure_result(diagnostics, kind_name, detected, path) if
              diagnostics.any?(&:error?)

            profile = parse_model(text.to_s, detected, kind_name)
            diagnostics.concat(profile.validate)
            attach_source(profile, path, text.to_s) unless path.to_s.empty?
            LoadResult.new(
              profile: profile,
              kind: kind_name,
              format: detected,
              path: path,
              diagnostics: diagnostics,
            )
          rescue StandardError => e
            failure(
              "invalid_profile",
              parse_error_message(detected || format, path, e),
              path.to_s,
              parse_error_details(detected || format, path, e),
              kind: kind_name || kind.to_s,
              format: detected || format.to_s,
              path: path,
            )
          end

          alias from_file load_file
          alias from_string load

          def format_for_path(path)
            FORMATS[File.extname(path.to_s).downcase]
          end

          private

          def model_class(kind)
            kind == "theme" ? ThemeProfile : SiteProfile
          end

          def normalize_kind(kind)
            name = kind.to_s.strip.downcase
            name = "site" if name.empty?
            KINDS.include?(name) ? name : nil
          end

          def normalize_format(format)
            return nil if format.nil?

            name = format.to_s.downcase.delete_prefix(".")
            name == "yml" ? "yaml" : name
          end

          def parse_plain(text, format)
            case format
            when "yaml"
              YAML.safe_load(
                text, permitted_classes: [], permitted_symbols: [],
                      aliases: false
              )
            when "json"
              JSON.parse(text)
            end
          end

          def parse_model(text, format, kind)
            klass = model_class(kind)
            case format
            when "yaml" then klass.from_yaml(text)
            when "json" then klass.from_json(text)
            end
          end

          def attach_source(profile, path, text)
            return if profile.nil? || path.to_s.empty?

            profile.source_path = File.expand_path(path.to_s)
            profile.source_dir = File.dirname(profile.source_path)
            profile.checksum = Digest::SHA256.hexdigest(text.to_s)
          end

          def data_only_diagnostics(raw, text)
            diagnostics = []
            markers = CODE_MARKERS.select { |marker| text.include?(marker) }
            unless markers.empty?
              diagnostics << diagnostic(
                "non_data_profile",
                "Profile contains non-data markers: #{markers.join(', ')}",
                "$",
                { "markers" => markers },
              )
            end
            if raw.nil? || !raw.is_a?(Hash)
              diagnostics << diagnostic(
                "invalid_profile",
                "Profile must be a mapping at the top level",
                "$",
              )
              return diagnostics
            end
            check_data_value(raw, "$", diagnostics, root: true)
            diagnostics
          end

          def check_data_value(value, path, diagnostics, root: false)
            case value
            when Hash
              value.each do |key, item|
                check_data_hash_entry(key, item, path, diagnostics, root)
              end
            when Array
              value.each_with_index do |item, index|
                check_data_value(item, "#{path}[#{index}]", diagnostics)
              end
            when *DATA_TYPES
              check_data_string(value, path, diagnostics)
            else
              diagnostics << diagnostic(
                "non_data_profile",
                "Profile value at '#{path}' is not plain data: " \
                "#{value.class}",
                path,
              )
            end
          end

          def check_data_hash_entry(key, item, path, diagnostics, root)
            unless key.is_a?(String)
              diagnostics << diagnostic(
                "non_data_profile",
                "Profile key at '#{path}' is not a string",
                path,
              )
              return
            end
            if FORBIDDEN_CODE_KEYS.include?(key)
              diagnostics << diagnostic(
                "non_data_profile",
                "Profile key '#{key}' is not allowed; profiles are data only",
                "#{path}.#{key}",
                { "key" => key },
              )
            end
            if root && FORBIDDEN_ROOT_KEYS.include?(key)
              diagnostics << diagnostic(
                "non_data_profile",
                "Profile must not declare navigation or document order " \
                "key '#{key}'",
                "$.#{key}",
                { "key" => key },
              )
            end
            check_data_value(item, "#{path}.#{key}", diagnostics)
          end

          def check_data_string(value, path, diagnostics)
            return unless value.is_a?(String)

            markers = CODE_MARKERS.select { |marker| value.include?(marker) }
            return if markers.empty?

            diagnostics << diagnostic(
              "non_data_profile",
              "Profile value at '#{path}' contains non-data markers: " \
              "#{markers.join(', ')}",
              path,
              { "markers" => markers },
            )
          end

          def unknown_key_diagnostics(value, klass, path = "$",
                                      diagnostics = [])
            return diagnostics unless value.is_a?(Hash)

            attributes = klass.attributes
            value.each do |key, item|
              attribute = attributes[key.to_sym] || attributes[key.to_s]
              if attribute.nil?
                diagnostics << diagnostic(
                  "unknown_profile_key",
                  "Unknown profile key '#{key}' at '#{path}'",
                  "#{path}.#{key}",
                  { "key" => key.to_s, "path" => "#{path}.#{key}" },
                )
                next
              end
              check_nested_keys(item, attribute, "#{path}.#{key}",
                                diagnostics)
            end
            diagnostics
          end

          def check_nested_keys(item, attribute, path, diagnostics)
            type = attribute.type
            return unless type.is_a?(Class) &&
              type <= Lutaml::Model::Serializable

            if attribute.collection?
              Array(item).each_with_index do |entry, index|
                unknown_key_diagnostics(
                  entry, type, "#{path}[#{index}]", diagnostics
                )
              end
            else
              unknown_key_diagnostics(item, type, path, diagnostics)
            end
          end

          def parse_error_message(format, path, error)
            location = path.to_s.empty? ? "" : " '#{path}'"
            "Cannot parse #{format} profile#{location}: " \
              "#{error.class}: #{error.message}"
          end

          def parse_error_details(format, path, error)
            details = { "format" => format.to_s }
            details["path"] = path.to_s unless path.to_s.empty?
            if defined?(Psych::SyntaxError) && error.is_a?(Psych::SyntaxError)
              details["line"] = error.line
              details["column"] = error.column
            end
            details
          end

          def failure_result(diagnostics, kind, format, path)
            LoadResult.new(
              profile: nil,
              kind: kind,
              format: format,
              path: path,
              diagnostics: diagnostics,
            )
          end

          def failure(code, message, subject, details, kind: nil,
                      format: nil, path: nil)
            diagnostic = diagnostic(code, message, subject, details)
            LoadResult.new(
              profile: nil,
              kind: kind,
              format: format,
              path: path,
              diagnostics: [diagnostic],
            )
          end

          def diagnostic(code, message, subject, details = {},
                         severity: "error")
            Diagnostic.new(
              code: code,
              severity: severity,
              message: message,
              subject: subject.to_s,
              details: details,
            )
          end
        end
      end
    end
  end
end
