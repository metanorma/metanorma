# frozen_string_literal: true

require "precono"
require_relative "../diagnostic"
require_relative "../log"

module Metanorma
  class Diagnostic < Lutaml::Model::Serializable
    # Presents a Metanorma::Diagnostic as a Precono::Diagnostic record
    # (the API data exposed by Metanorma::Compile#diagnostics). The
    # existing diagnostics report (Report JSON / Terminal text) stays the
    # boundary presenter over the internal model.
    class PreconoPresenter
      SOURCE = "metanorma"
      POLICY_SEVERITY = {
        "error" => "error", "warning" => "warning",
        "info" => "info", "suppressed" => "hint"
      }.freeze
      CODE_INVALID = /[^A-Z0-9]+/
      # The Precono pointer_scheme for a document element anchor
      # (Precono schema 0.2, PS 0001 "Migrating from 0.1").
      POINTER_SCHEME_ELEMENT_ID = "element-id"

      attr_reader :diagnostic

      def initialize(diagnostic)
        @diagnostic = diagnostic
      end

      # Present one Metanorma::Diagnostic as a frozen,
      # Ractor-shareable Precono::Diagnostic.
      def self.present(diagnostic)
        new(diagnostic).to_precono
      end

      # Present a collection as a frozen array of Precono::Diagnostic.
      def self.present_all(diagnostics)
        Precono::DeepFreeze.call(Array(diagnostics).map { |d| present(d) })
      end

      def to_precono
        Precono::Diagnostic.new(
          code: code_for(diagnostic),
          severity: severity_for(diagnostic),
          message: PreconoPresenter.text(diagnostic.message),
          source: SOURCE,
          status: status_for(diagnostic),
          location: location_for(diagnostic),
          notes: notes_for(diagnostic),
          related: related_for(diagnostic),
          metadata: metadata_for(diagnostic),
        )
      end

      # Precono codes are upper-case, underscore-separated tokens
      # (^[A-Z][A-Z0-9_]*$). Existing validator codes (STANDOC_38,
      # ISO_69, GB_*) pass through unchanged; dotted catalog codes
      # (standoc.style.table-title), rng:x rules and exception class
      # names are normalised, and a code outside the declared namespaces
      # takes the METANORMA_ prefix.
      def code_for(item)
        code = normalize_code(item.rule_id)
        declared_prefix?(code) ? code : "METANORMA_#{code}"
      end

      def severity_for(item)
        POLICY_SEVERITY[item.policy.to_s] ||
          (item.severity &&
           Metanorma::Diagnostic::SEVERITY_POLICY[item.severity]) ||
          "info"
      end

      def status_for(item)
        item.policy.to_s == "suppressed" ? "suppressed" : nil
      end

      def location_for(item)
        attributes = {}
        add_span_location(attributes, item.source_span)
        element_id = element_id_for(item)
        if element_id
          attributes[:pointer] = element_id
          attributes[:pointer_scheme] = POINTER_SCHEME_ELEMENT_ID
        end
        attributes.empty? ? nil : Precono::Location.new(**attributes)
      end

      def notes_for(item)
        remediation = PreconoPresenter.text(item.remediation)
        remediation.empty? ? nil : [remediation]
      end

      def related_for(item)
        causes = Array(item.causes)
        causes.empty? and return nil

        causes.map do |cause|
          message = PreconoPresenter.text(cause.message)
          Precono::RelatedDiagnostic.new(
            code: code_for(cause),
            message: message.empty? ? nil : message,
            location: location_for(cause),
          )
        end
      end

      def metadata_for(item)
        metadata = {}
        present_fields(item).each { |key, value| metadata[key] = value }
        metadata.empty? ? nil : metadata
      end

      # +str+ as valid UTF-8 so the record can always be serialized.
      def self.text(str)
        value = str.to_s
        return value if value.encoding == Encoding::UTF_8 && value.valid_encoding?
        return value.dup.scrub if value.encoding == Encoding::BINARY

        value.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
      rescue Encoding::ConverterNotFoundError
        value.dup.force_encoding(Encoding::UTF_8).scrub
      end

      private

      def normalize_code(raw)
        code = PreconoPresenter.text(raw).upcase
          .gsub(CODE_INVALID, "_").gsub(/\A_+/, "").gsub(/_+\z/, "")
        code.empty? || code.match?(/\A[0-9]/) ? "UNKNOWN" : code
      end

      def declared_prefix?(code)
        Metanorma::Log::CODE_PREFIXES.any? { |prefix| code.start_with?(prefix) }
      end

      # Schema 0.2 Location: the source file is the artifact (an RFC 3986
      # URI reference — the relative path as given when the span names
      # one), the source position a point range, the node anchor a
      # pointer with the element-id scheme.
      def add_span_location(attributes, span)
        span or return
        file = PreconoPresenter.text(span.file)
        attributes[:artifact] = file unless file.empty?
        range = span_range(span)
        attributes[:range] = range if range
      end

      # SourceSpan knows only the start of the finding (1-based line and
      # column), so the range is a point: start and end are the same
      # position (PS 0001: "use the same position for a point").
      def span_range(span)
        line = positive_integer(span.line)
        column = positive_integer(span.column)
        return nil unless line || column

        point = Precono::Position.new(line: line, column: column)
        Precono::Range.new(start: point, end: point)
      end

      def positive_integer(value)
        value.is_a?(Integer) && value.positive? ? value : nil
      end

      def element_id_for(item)
        [item.node_anchor, item.node_id]
          .map { |value| PreconoPresenter.text(value) }
          .find { |value| !value.empty? }
      end

      def present_fields(item)
        {
          "metanorma.stage" => item.stage,
          "metanorma.rule_id" => item.rule_id,
          "metanorma.policy" => item.policy,
          "metanorma.message_ref" => item.message_ref,
          "metanorma.channel" => item.channel,
        }.filter_map do |key, value|
          text = PreconoPresenter.text(value)
          [key, text] unless text.empty?
        end
      end
    end
  end
end
