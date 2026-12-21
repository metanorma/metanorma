# frozen_string_literal: true

require "lutaml/model"
require_relative "../diagnostic"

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

      # Writes <basename>.diagnostics.json and returns its path.
      def write(basename)
        path = "#{basename}#{SUFFIX}"
        File.write(path, to_json)
        path
      end
    end
  end
end
