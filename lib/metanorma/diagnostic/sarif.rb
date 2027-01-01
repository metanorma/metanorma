# frozen_string_literal: true

require "lutaml/model"
require_relative "../diagnostic"
require_relative "artifact_uri"

module Metanorma
  class Diagnostic < Lutaml::Model::Serializable
    # SARIF 2.1.0 serializer: wrapper models (log, run, tool, result,
    # location) built from Diagnostic objects. Their json mappings are the
    # serializer: use Sarif::Log.from_diagnostics(...).to_json.
    module Sarif
      VERSION = "2.1.0"
      SCHEMA_URI = "https://json.schemastore.org/sarif-2.1.0.json"
      TOOL_NAME = "metanorma"

      # Diagnostic policy -> SARIF result level. A suppressed diagnostic is
      # reported at level "none" with an in-source suppression.
      LEVELS = { "error" => "error", "warning" => "warning",
                 "info" => "note", "suppressed" => "none" }.freeze

      class Message < Lutaml::Model::Serializable
        attribute :text, :string

        json do
          map "text", to: :text, render_empty: true
        end
      end

      class ArtifactLocation < Lutaml::Model::Serializable
        attribute :uri, :string

        json do
          map "uri", to: :uri
        end
      end

      class Region < Lutaml::Model::Serializable
        attribute :start_line, :integer
        attribute :start_column, :integer

        json do
          map "startLine", to: :start_line
          map "startColumn", to: :start_column
        end
      end

      class PhysicalLocation < Lutaml::Model::Serializable
        attribute :artifact_location, ArtifactLocation
        attribute :region, Region

        json do
          map "artifactLocation", to: :artifact_location
          map "region", to: :region
        end
      end

      class LogicalLocation < Lutaml::Model::Serializable
        attribute :name, :string

        json do
          map "name", to: :name
        end
      end

      class Location < Lutaml::Model::Serializable
        attribute :id, :integer
        attribute :physical_location, PhysicalLocation
        attribute :logical_locations, LogicalLocation, collection: true
        attribute :message, Message

        json do
          map "id", to: :id
          map "physicalLocation", to: :physical_location
          map "logicalLocations", to: :logical_locations
          map "message", to: :message
        end
      end

      class Suppression < Lutaml::Model::Serializable
        attribute :kind, :string

        json do
          map "kind", to: :kind, render_empty: true
        end
      end

      class Result < Lutaml::Model::Serializable
        attribute :rule_id, :string
        attribute :level, :string
        attribute :message, Message
        attribute :locations, Location, collection: true
        attribute :related_locations, Location, collection: true
        attribute :suppressions, Suppression, collection: true

        json do
          map "ruleId", to: :rule_id
          map "level", to: :level
          map "message", to: :message
          map "locations", to: :locations
          map "relatedLocations", to: :related_locations
          map "suppressions", to: :suppressions
        end

        # +document+ is the artifact for a span with no file of its own
        # (log entries record only the line).
        def self.from_diagnostic(diag, document: nil)
          new(rule_id: diag.rule_id, level: LEVELS[diag.policy],
              message: Message.new(text: text_of(diag)),
              locations: locations_of(diag, document),
              related_locations: related_of(diag, document),
              suppressions: suppressions_of(diag))
        end

        def self.text_of(diag)
          [diag.message, diag.remediation].compact.reject(&:empty?)
            .join(" -- ")
        end

        def self.locations_of(diag, document)
          loc = location_of(diag, document) or return []
          [loc]
        end

        def self.location_of(diag, document, id: nil, message: nil)
          physical = physical_of(diag.source_span, document)
          logical = [diag.node_anchor, diag.node_id].compact
            .reject(&:empty?).uniq.map { |n| LogicalLocation.new(name: n) }
          physical.nil? && logical.empty? and return nil
          Location.new(id: id, physical_location: physical,
                       logical_locations: logical, message: message)
        end

        # SARIF requires a physicalLocation to name its artifact: a span
        # with no file uses the document, and with neither there is no
        # physical location (the logical locations still apply).
        def self.physical_of(span, document)
          span or return nil
          path = [span.file, document].find { |f| f && !f.empty? }
          uri = ArtifactUri.for(path) or return nil
          region = region_of(span)
          artifact = ArtifactLocation.new(uri: uri)
          PhysicalLocation.new(artifact_location: artifact, region: region)
        end

        # SARIF lines and columns start at 1: anything lower is unknown.
        def self.region_of(span)
          span.line&.positive? or return nil
          Region.new(start_line: span.line,
                     start_column: (span.column if span.column&.positive?))
        end

        # Each cause is a related location carrying the cause's message;
        # a cause with no position still appears, as a message-only
        # location.
        def self.related_of(diag, document)
          Array(diag.causes).each_with_index.map do |cause, i|
            message = Message.new(text: cause.message.to_s)
            location_of(cause, document, id: i, message: message) ||
              Location.new(id: i, message: message)
          end
        end

        def self.suppressions_of(diag)
          diag.policy == "suppressed" or return []
          [Suppression.new(kind: "inSource")]
        end
        private_class_method :text_of, :locations_of, :location_of,
                             :physical_of, :region_of, :related_of,
                             :suppressions_of
      end

      class Driver < Lutaml::Model::Serializable
        attribute :name, :string

        json do
          map "name", to: :name, render_empty: true
        end
      end

      class Tool < Lutaml::Model::Serializable
        attribute :driver, Driver

        json do
          map "driver", to: :driver
        end
      end

      class Run < Lutaml::Model::Serializable
        attribute :tool, Tool
        attribute :results, Result, collection: true

        json do
          map "tool", to: :tool
          map "results", to: :results, render_empty: true
        end
      end

      class Log < Lutaml::Model::Serializable
        attribute :schema, :string
        attribute :version, :string
        attribute :runs, Run, collection: true

        json do
          map "$schema", to: :schema
          map "version", to: :version
          map "runs", to: :runs, render_empty: true
        end

        def self.from_diagnostics(diagnostics, document: nil)
          results = Array(diagnostics).map do |d|
            Result.from_diagnostic(d, document: document)
          end
          run = Run.new(tool: Tool.new(driver: Driver.new(name: TOOL_NAME)),
                        results: results)
          new(schema: SCHEMA_URI, version: VERSION, runs: [run])
        end
      end
    end
  end
end
