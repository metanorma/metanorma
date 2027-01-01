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

      # Prefer the typed stream. For legacy message-only stores the
      # caller supplies the missing stage.
      def self.from_log(log, document:, stage: :validation)
        log.respond_to?(:diagnostics) and
          return new(document: document, diagnostics: log.diagnostics)
        diagnostics = log.messages.map do |e|
          Diagnostic.from_log_entry(e, stage: stage)
        end
        new(document: document, diagnostics: diagnostics)
      end

      # Legacy ids can cover several findings on one element. Only
      # namespaced rules have a stable identity for merging channels.
      # When channels disagree, keep the stricter policy
      # so a duplicate warning cannot hide a build failure.
      def self.aggregate(*streams)
        groups = streams.flatten.group_by.with_index do |diagnostic, index|
          identity(diagnostic) || index
        end
        groups.values.map { |items| items.min_by { |item| rank(item) } }
      end

      def self.identity(diagnostic)
        anchor = diagnostic.node_anchor || diagnostic.node_id
        [diagnostic.rule_id, anchor] if anchor && diagnostic.namespace
      end

      def self.rank(diagnostic)
        [Diagnostic::POLICIES.index(diagnostic.policy) || Diagnostic::POLICIES.size,
         diagnostic.severity || 4]
      end
      private_class_method :identity, :rank

      def by_namespace
        Array(diagnostics).group_by(&:namespace)
      end

      # Output file suffix per diagnostics format.
      SUFFIXES = { json: SUFFIX, sarif: ".diagnostics.sarif",
                   lsp: ".diagnostics.lsp.json" }.freeze

      # The report in the given format: :json (default), :sarif or :lsp.
      # +source+ is the path of the source file, which SARIF and LSP name
      # where a diagnostic records no file; the document name otherwise.
      def render(format = :json, source: document)
        case format.to_sym
        when :json then to_json
        when :sarif
          Sarif::Log.from_diagnostics(diagnostics, document: source).to_json
        when :lsp then Lsp.to_json(diagnostics, document: source)
        else
          raise ArgumentError, "diagnostics format is `#{format}`, " \
                               "must be one of #{SUFFIXES.keys.join(', ')}"
        end
      end

      # Writes <basename>.diagnostics.json (or the sarif / lsp file for
      # that format) and returns its path.
      def write(basename, format: :json, source: document)
        content = render(format, source: source)
        path = "#{basename}#{SUFFIXES.fetch(format.to_sym)}"
        File.write(path, content)
        path
      end
    end
  end
end
