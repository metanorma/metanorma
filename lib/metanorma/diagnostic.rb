# frozen_string_literal: true

require "lutaml/model"
require_relative "diagnostic/source_span"

module Metanorma
  # A typed diagnostic: one finding raised while processing a document,
  # with the policy it falls under, where it points, and the diagnostics
  # that caused it (a cause chain of the same type).
  #
  # The attribute set mirrors the planned standoc-models LML SSOT
  # diagnostic types (metanorma/metanorma#1822); keep the two in step
  # until this model is generated from that source.
  #
  # The json mapping below is the JSON serializer: use #to_json and
  # .from_json, not hand-rolled hashes. String and collection mappings
  # set render_empty: true so "" and [] survive the round trip (log
  # entries carry context "" when they have no location); nil is still
  # left out.
  class Diagnostic < Lutaml::Model::Serializable
    STAGES = %w(parse lift composition validation presentation).freeze
    POLICIES = %w(error warning info suppressed).freeze

    # Log severity scale (utils Log): 0 abort; 1 serious; 2 not serious;
    # 3 info only.
    SEVERITY_POLICY = { 0 => "error", 1 => "error", 2 => "warning",
                        3 => "info" }.freeze

    attribute :rule_id, :string
    attribute :stage, :string, values: STAGES
    attribute :node_anchor, :string
    attribute :node_id, :string
    attribute :source_span, SourceSpan
    attribute :severity, :integer
    attribute :policy, :string, values: POLICIES
    attribute :message_ref, :string
    attribute :message, :string
    attribute :remediation, :string
    attribute :context, :string
    attribute :causes, Diagnostic, collection: true

    json do
      map "rule_id", to: :rule_id, render_empty: true
      map "stage", to: :stage, render_empty: true
      map "node_anchor", to: :node_anchor, render_empty: true
      map "node_id", to: :node_id, render_empty: true
      map "source_span", to: :source_span
      map "severity", to: :severity
      map "policy", to: :policy, render_empty: true
      map "message_ref", to: :message_ref, render_empty: true
      map "message", to: :message, render_empty: true
      map "remediation", to: :remediation, render_empty: true
      map "context", to: :context, render_empty: true
      map "causes", to: :causes, render_empty: true
    end

    # Builds a diagnostic from a Metanorma::Utils::Log entry hash
    # (Log#create_entry: error_id, severity, error, context, line,
    # anchor, id). The log's zero-padded line ("000000" when unknown)
    # becomes the span's line, nil when unknown. The stage must be one of
    # STAGES: the model checks values only on validate!, so a stage
    # outside them is rejected here rather than written to the report.
    def self.from_log_entry(entry, stage:)
      severity = entry[:severity]
      new(rule_id: entry[:error_id], stage: known_stage(stage),
          node_anchor: entry[:anchor], node_id: entry[:id],
          source_span: source_span_for(entry),
          severity: severity, policy: SEVERITY_POLICY[severity],
          message_ref: entry[:message_ref], message: entry[:error],
          remediation: entry[:remediation], context: entry[:context])
    end

    def self.known_stage(stage)
      s = stage.to_s
      STAGES.include?(s) and return s
      raise ArgumentError,
            "stage is `#{s}`, must be one of #{STAGES.join(', ')}"
    end
    private_class_method :known_stage

    def self.source_span_for(entry)
      line = Integer(entry[:line].to_s, 10, exception: false)
      line = nil if line&.zero?
      file = entry[:file]
      file.nil? && line.nil? and return nil
      SourceSpan.new(file: file, line: line)
    end
    private_class_method :source_span_for
  end
end
