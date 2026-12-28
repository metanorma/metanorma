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

      # Writes <basename>.diagnostics.json and returns its path.
      def write(basename)
        path = "#{basename}#{SUFFIX}"
        File.write(path, to_json)
        path
      end
    end
  end
end
