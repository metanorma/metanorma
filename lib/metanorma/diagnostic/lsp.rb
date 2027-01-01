# frozen_string_literal: true

require "json"
require "lutaml/model"
require_relative "../diagnostic"
require_relative "artifact_uri"

module Metanorma
  class Diagnostic < Lutaml::Model::Serializable
    # LSP Diagnostic serializer: wrapper models for the Language Server
    # Protocol Diagnostic (range, severity, code, source, message,
    # relatedInformation from causes). Positions are zero-based; the
    # model's lines and columns are one-based.
    module Lsp
      SOURCE = "metanorma"

      # Diagnostic policy -> LSP DiagnosticSeverity: 1 Error, 2 Warning,
      # 3 Information, 4 Hint (suppressed diagnostics are hints).
      SEVERITIES = { "error" => 1, "warning" => 2, "info" => 3,
                     "suppressed" => 4 }.freeze

      class Position < Lutaml::Model::Serializable
        attribute :line, :integer
        attribute :character, :integer

        json do
          map "line", to: :line, render_empty: true
          map "character", to: :character, render_empty: true
        end

        # Zero-based from the model's one-based line and column; an
        # unknown value is the start (0).
        def self.from_span(span)
          new(line: zero_based(span&.line), character: zero_based(span&.column))
        end

        def self.zero_based(number)
          number&.positive? ? number - 1 : 0
        end
        private_class_method :zero_based
      end

      class Range < Lutaml::Model::Serializable
        attribute :start, Position
        attribute :finish, Position

        json do
          map "start", to: :start
          map "end", to: :finish
        end

        # Zero-width at the diagnostic's position.
        def self.from_span(span)
          new(start: Position.from_span(span),
              finish: Position.from_span(span))
        end
      end

      class Location < Lutaml::Model::Serializable
        attribute :uri, :string
        attribute :range, Range

        json do
          map "uri", to: :uri, render_empty: true
          map "range", to: :range
        end
      end

      class RelatedInformation < Lutaml::Model::Serializable
        attribute :location, Location
        attribute :message, :string

        json do
          map "location", to: :location
          map "message", to: :message, render_empty: true
        end
      end

      class Entry < Lutaml::Model::Serializable
        attribute :range, Range
        attribute :severity, :integer
        attribute :code, :string
        attribute :source, :string
        attribute :message, :string
        attribute :related_information, RelatedInformation, collection: true

        json do
          map "range", to: :range
          map "severity", to: :severity
          map "code", to: :code
          map "source", to: :source
          map "message", to: :message, render_empty: true
          map "relatedInformation", to: :related_information
        end

        # +document+ is the artifact for a cause with no file of its own.
        def self.from_diagnostic(diag, document: nil)
          located, unlocated = split_causes(diag, document)
          new(range: Range.from_span(diag.source_span),
              severity: SEVERITIES[diag.policy], code: diag.rule_id,
              source: SOURCE, message: message_of(diag, unlocated.map(&:first)),
              related_information: located.map { |c, uri| related(c, uri) })
        end

        # [cause, uri] pairs, those with a file to name first.
        def self.split_causes(diag, document)
          Array(diag.causes).map { |c| [c, uri_of(c, diag, document)] }
            .partition { |_, uri| uri }
        end

        # A cause is related information at its own span, falling back
        # to the diagnostic's file, then the document.
        def self.uri_of(cause, diag, document)
          path = [cause.source_span&.file, diag.source_span&.file, document]
            .find { |f| f && !f.empty? }
          ArtifactUri.for(path)
        end

        def self.related(cause, uri)
          location = Location.new(uri: uri,
                                  range: Range.from_span(cause.source_span))
          RelatedInformation.new(location: location,
                                 message: cause.message.to_s)
        end

        # LSP requires a URI in relatedInformation, so a cause with no
        # file to name stays in the message.
        def self.message_of(diag, unlocated)
          [diag.message, *unlocated.map(&:message)].map(&:to_s)
            .reject(&:empty?).join(" -- ")
        end
        private_class_method :split_causes, :uri_of, :related, :message_of
      end

      # The LSP diagnostics for a list of model diagnostics, as a JSON
      # array (the shape of PublishDiagnosticsParams#diagnostics).
      def self.to_json(diagnostics, document: nil)
        entries = Array(diagnostics).map do |d|
          ::JSON.parse(Entry.from_diagnostic(d, document: document).to_json)
        end
        ::JSON.pretty_generate(entries)
      end
    end
  end
end
