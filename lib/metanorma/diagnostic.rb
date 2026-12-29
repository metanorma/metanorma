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
    attribute :params, :hash
    attribute :channel, :string
    attribute :citation, :string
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
      map "params", to: :params
      map "channel", to: :channel
      map "citation", to: :citation
      map "message", to: :message, render_empty: true
      map "remediation", to: :remediation, render_empty: true
      map "context", to: :context, render_empty: true
      map "causes", to: :causes, render_empty: true
    end

    def namespace
      rule_id.to_s.include?(".") ? rule_id.split(".").first : nil
    end

    # Builds a diagnostic from a Metanorma::Utils::Log entry hash
    # (Log#create_entry: error_id, severity, error, context, line,
    # anchor, id, location). The log's zero-padded line ("000000" when
    # unknown) becomes the span's line, nil when unknown. The stage must
    # be one of STAGES: the model checks values only on validate!, so a
    # stage outside them is rejected here rather than written to the
    # report.
    #
    # An entry raised on an Asciidoctor node or a location string keeps
    # its position only in :location (what err.html shows): the line of
    # "Asciidoctor Line N" / "XML Line N" fills the span, and the id of
    # "ID x" fills the node anchor when the entry has neither anchor nor
    # id.
    def self.from_log_entry(entry, stage:)
      severity = entry[:severity]
      new(rule_id: entry[:error_id], stage: known_stage(stage),
          node_anchor: anchor_for(entry), node_id: entry[:id],
          source_span: source_span_for(entry),
          severity: severity, policy: SEVERITY_POLICY[severity],
          message_ref: entry[:message_ref] || entry[:error_id]&.to_s,
          message: entry[:error],
          **entry.slice(:channel, :citation, :params, :remediation, :context))
    end

    # Builds an error-policy diagnostic (severity 0, abort) from an
    # exception a pipeline stage raised: the exception class is the rule
    # id, its backtrace goes in context, and exception.cause, followed to
    # its end, becomes the cause chain. An anonymous exception class is
    # named after its nearest named ancestor, and message and backtrace
    # are made valid UTF-8 so the report can always be written.
    def self.from_exception(err, stage:)
      rule_id = exception_rule_id(err)
      new(rule_id: rule_id, stage: known_stage(stage), severity: 0,
          policy: SEVERITY_POLICY[0], message_ref: rule_id,
          message: utf8(err.message),
          context: utf8(Array(err.backtrace).join("\n")),
          causes: err.cause ? [from_exception(err.cause, stage:)] : [])
    end

    def self.exception_rule_id(err)
      err.class.ancestors.find { |a| a.is_a?(Class) && a.name }.name
    end
    private_class_method :exception_rule_id

    # +str+ as valid UTF-8: a string in another encoding is transcoded,
    # and bytes that are not valid (or binary bytes) become U+FFFD.
    def self.utf8(str)
      s = str.to_s
      [Encoding::UTF_8, Encoding::BINARY].include?(s.encoding) and
        return s.dup.force_encoding(Encoding::UTF_8).scrub
      s.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
    end
    private_class_method :utf8

    def self.known_stage(stage)
      s = stage.to_s
      STAGES.include?(s) and return s
      raise ArgumentError,
            "stage is `#{s}`, must be one of #{STAGES.join(', ')}"
    end
    private_class_method :known_stage

    LOCATION_LINE = /\A(?:Asciidoctor|XML) Line (\d+)/
    LOCATION_ID = /\AID (\S.*)\z/
    private_constant :LOCATION_LINE, :LOCATION_ID

    def self.anchor_for(entry)
      entry[:anchor] || entry[:id] and return entry[:anchor]
      entry[:location].to_s[LOCATION_ID, 1]
    end
    private_class_method :anchor_for

    def self.line_for(entry)
      [entry[:line], entry[:location].to_s[LOCATION_LINE, 1]]
        .map { |v| Integer(v.to_s, 10, exception: false) }
        .find { |n| n&.positive? }
    end
    private_class_method :line_for

    def self.source_span_for(entry)
      line = line_for(entry)
      file = entry[:file]
      file.nil? && line.nil? and return nil
      SourceSpan.new(file: file, line: line)
    end
    private_class_method :source_span_for
  end
end
