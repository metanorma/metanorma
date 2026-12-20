# frozen_string_literal: true

require "json"
require "yaml"

module Metanorma
  module Document
    module Collection
      # Loads a serialized collection graph document (YAML or JSON) into the
      # Graph model. Supports the graph document shape (schema_version,
      # metadata, nodes, relations) and a document wrapped under a top-level
      # graph key. Parse and shape problems are reported as typed
      # diagnostics; the graph validation diagnostics are returned alongside.
      class GraphLoader
        FORMATS = {
          ".yaml" => "yaml",
          ".yml" => "yaml",
          ".json" => "json",
        }.freeze

        class << self
          def load_file(path, adapter: "collection-graph", root: nil)
            path = path.to_s
            format = format_for_path(path)
            if format.nil?
              return error_result(
                adapter, root || File.dirname(path),
                "invalid_graph",
                "Unsupported collection graph format for '#{path}'",
                path,
                { "path" => path, "allowed" => FORMATS.keys }
              )
            end
            load(File.read(path), format: format, path: path,
                                  adapter: adapter, root: root || File.dirname(path))
          rescue SystemCallError => e
            error_result(
              adapter, root,
              "graph_not_found",
              "Cannot read collection graph '#{path}': #{e.message}",
              path,
              { "path" => path }
            )
          end

          def load(text, format: "yaml", path: nil, adapter: "collection-graph",
                   root: nil)
            fmt = normalize_format(format)
            unless FORMATS.value?(fmt)
              return error_result(
                adapter, root, "invalid_graph",
                "Unsupported collection graph format '#{format}'",
                path.to_s,
                { "format" => format.to_s, "allowed" => FORMATS.values }
              )
            end

            document = parse_document(text.to_s, fmt)
            diagnostics = []
            graph = build_graph(document, fmt, text.to_s, diagnostics, path)
            diagnostics.concat(graph.validate.diagnostics) if graph
            SourceResult.new(
              adapter: adapter.to_s,
              root: root.to_s,
              graph: graph,
              diagnostics: dedupe(diagnostics),
            )
          rescue StandardError => e
            error_result(
              adapter, root,
              "invalid_graph",
              parse_error_message(fmt, path, e),
              path.to_s,
              parse_error_details(fmt, path, e)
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

          def parse_document(text, format)
            format == "json" ? JSON.parse(text) : YAML.safe_load(text, aliases: true)
          end

          def build_graph(document, format, text, diagnostics, path)
            unless document.is_a?(Hash)
              diagnostics << shape_diagnostic(
                "Collection graph document must be a mapping",
                path, { "shape" => document.class.name }
              )
              return nil
            end

            if document.key?("nodes") || document.key?("relations")
              return parse_graph_model(text, format)
            end

            normalized = unwrap_document(document, diagnostics, path)
            if normalized.nil?
              return nil
            end

            graph = parse_graph_model(normalized.to_yaml, "yaml")
            unless graph.nodes.any? || graph.relations.any?
              diagnostics << shape_diagnostic(
                "Collection graph document has no nodes or relations",
                path, { "keys" => normalized.keys.map(&:to_s).sort }
              )
            end
            graph
          end

          def parse_graph_model(text, format)
            format == "json" ? Graph.from_json(text) : Graph.from_yaml(text)
          end

          # Accepts both the direct graph document shape and a wrapper with
          # the graph under a `graph` key. Preserves top-level
          # schema_version/metadata when the wrapped payload omits them.
          def unwrap_document(document, diagnostics, path)
            if document.key?("nodes") || document.key?("relations")
              return document
            end

            wrapped = document["graph"] || document[:graph]
            if wrapped.is_a?(Hash)
              merged = {}
              %w[schema_version metadata].each do |key|
                value = document[key] || document[key.to_sym]
                merged[key] = value unless value.nil?
              end
              return merged.merge(stringify_keys(wrapped))
            end

            diagnostics << shape_diagnostic(
              "Collection graph document has no nodes key",
              path, { "keys" => document.keys.map(&:to_s).sort }
            )
            nil
          end

          def stringify_keys(value)
            case value
            when Hash
              value.each_with_object({}) do |(key, item), result|
                result[key.to_s] = stringify_keys(item)
              end
            when Array
              value.map { |item| stringify_keys(item) }
            else
              value
            end
          end

          def shape_diagnostic(message, path, details)
            Diagnostic.new(
              code: "invalid_graph",
              severity: "error",
              message: message,
              subject: path.to_s,
              details: details.merge("path" => path.to_s),
            )
          end

          def parse_error_message(format, path, error)
            location = path.to_s.empty? ? "" : " '#{path}'"
            "Cannot parse #{format} collection graph#{location}: " \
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

          def error_result(adapter, root, code, message, subject, details)
            diagnostic = Diagnostic.new(
              code: code,
              severity: "error",
              message: message,
              subject: subject.to_s,
              details: details,
            )
            SourceResult.new(
              adapter: adapter.to_s,
              root: root.to_s,
              graph: nil,
              diagnostics: [diagnostic],
            )
          end

          def dedupe(diagnostics)
            seen = {}
            diagnostics.each_with_object([]) do |diagnostic, result|
              key = [diagnostic.code.to_s, diagnostic.subject.to_s,
                     diagnostic.message.to_s]
              next if seen[key]

              seen[key] = true
              result << diagnostic
            end
          end
        end
      end
    end
  end
end
