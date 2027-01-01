# frozen_string_literal: true

require "json"
require "yaml"
require "lutaml/model"
require_relative "../../../diagnostic"
require_relative "../validation_result"

module Metanorma
  module Document
    module Reference
      module Validators
        # Prototype validator for structured data references (YAML, JSON
        # and Lutaml modelling-language files): syntax is parsed through
        # Lutaml when a model is supplied (JSON/YAML syntax otherwise), and
        # a Lutaml model's own #validate reports schema errors (missing
        # required attributes and the like). Format plugins extend this by
        # registering a validator keyed by their media type/extension.
        class Structured
          NAME = "structured"
          MEDIA_TYPES = %w[
            application/json application/yaml application/x-yaml text/yaml
            application/lml
          ].freeze
          EXTENSIONS = %w[json yaml yml lml].freeze

          attr_reader :name, :media_types, :extensions, :model

          def initialize(model: nil, media_types: nil, extensions: nil)
            @model = model
            @media_types = media_types || MEDIA_TYPES
            @extensions = extensions || EXTENSIONS
            @name = model ? "lutaml:#{model.name}" : NAME
          end

          def validate(path, model: self.model, include_content: false,
**_options)
            path = File.expand_path(path.to_s)
            format = File.extname(path).downcase == ".json" ? :json : :yaml
            diagnostics = []
            valid = true
            content = nil
            begin
              text = File.read(path, encoding: "utf-8")
              content = text if include_content
              parsed = parse(text, format, model)
              valid = validate_model(parsed, model, path, diagnostics) if model
            rescue JSON::ParserError => e
              line, column = json_position(e)
              diagnostics << diagnostic("REF_JSON_PARSE", path,
                                        "Invalid JSON: #{e.message}",
                                        line: line, column: column)
              valid = false
            rescue Psych::SyntaxError => e
              diagnostics << diagnostic("REF_YAML_PARSE", path,
                                        "Invalid YAML: #{e.message}",
                                        line: e.line, column: e.column)
              valid = false
            rescue Lutaml::Model::Error => e
              diagnostics << diagnostic("REF_LUTAML_PARSE", path,
                                        "Invalid document: #{e.message}")
              valid = false
            rescue StandardError => e
              diagnostics << diagnostic("REF_STRUCTURED_PARSE", path,
                                        "Invalid document: #{e.class}: #{e.message}")
              valid = false
            end
            ValidationResult.new(
              valid: valid, diagnostics: diagnostics,
              content: include_content ? content : nil
            )
          end

          private

          def parse(text, format, model)
            if model
              format == :json ? model.from_json(text) : model.from_yaml(text)
            else
              format == :json ? JSON.parse(text) : YAML.safe_load(text)
            end
          end

          def validate_model(parsed, _model, path, diagnostics)
            errors = parsed.respond_to?(:validate) ? parsed.validate : []
            Array(errors).each do |error|
              message = error.respond_to?(:message) ? error.message : error.to_s
              diagnostics << diagnostic("REF_SCHEMA", path, message)
            end
            Array(errors).empty?
          end

          def json_position(error)
            match = /at line (\d+) column (\d+)/.match(error.message.to_s)
            match ? [match[1].to_i, match[2].to_i] : [nil, nil]
          end

          def diagnostic(code, path, message, line: nil, column: nil)
            Metanorma::Diagnostic.new(
              rule_id: code, stage: "validation",
              source_span: Metanorma::Diagnostic::SourceSpan.new(
                file: path, line: line, column: column,
              ),
              severity: 1, policy: "error", message_ref: code,
              message: "#{message} (#{path})"
            )
          end
        end
      end
    end
  end
end
