# frozen_string_literal: true

require "lutaml/model"
require_relative "../diagnostic"
require_relative "sarif"
require_relative "lsp"

module Metanorma
  class Diagnostic < Lutaml::Model::Serializable
    # The machine-readable diagnostics report for one document: the
    # document name and its diagnostics. Its json mapping is the
    # <basename>.diagnostics.json serializer.
    class Report < Lutaml::Model::Serializable
      SUFFIX = ".diagnostics.json"

      attribute :document, :string
      attribute :diagnostics, Diagnostic, collection: true

      json do
        map "document", to: :document, render_empty: true
        map "diagnostics", to: :diagnostics, render_empty: true
      end

      # Builds a report from a Metanorma::Utils::Log (its #messages
      # entries). Log entries do not record the processing stage, so the
      # caller names it.
      def self.from_log(log, document:, stage: :validation)
        diagnostics = log.messages.map do |e|
          Diagnostic.from_log_entry(e, stage: stage)
        end
        new(document: document, diagnostics: diagnostics)
      end

      # Output file suffix per diagnostics format.
      SUFFIXES = { json: SUFFIX, sarif: ".diagnostics.sarif",
                   lsp: ".diagnostics.lsp.json" }.freeze

      # The report in the given format: :json (default), :sarif or :lsp.
      def render(format = :json)
        case format.to_sym
        when :json then to_json
        when :sarif
          Sarif::Log.from_diagnostics(diagnostics, document: document).to_json
        when :lsp then Lsp.to_json(diagnostics)
        else
          raise ArgumentError, "diagnostics format is `#{format}`, " \
                               "must be one of #{SUFFIXES.keys.join(', ')}"
        end
      end

      # Writes <basename>.diagnostics.json (or the sarif / lsp file for
      # that format) and returns its path.
      def write(basename, format: :json)
        content = render(format)
        path = "#{basename}#{SUFFIXES.fetch(format.to_sym)}"
        File.write(path, content)
        path
      end
    end
  end
end
