# frozen_string_literal: true

require_relative "../diagnostic"

module Metanorma
  class Diagnostic < Lutaml::Model::Serializable
    # Each log owns its catalog. A code names the rule, while the table
    # key names its message and remains an alias for old validation files.
    class Catalog
      attr_accessor :language

      def initialize(messages)
        @messages = messages
        @refs = {}
        register(messages)
      end

      def register(messages)
        messages.each do |ref, definition|
          code = definition[:rule_id] or next
          existing = @refs[code]
          existing && existing != ref and
            raise ArgumentError, "duplicate diagnostic code #{code}"
          @refs[code] = ref
        end
      end

      def reference(code)
        @refs.fetch(code.to_s, code)
      end

      # Overlays may change publisher wording and policy, but never the
      # identity, origin or parameter contract of an inherited rule.
      def overlay(entries)
        entries.each do |code, data|
          ref = @refs.fetch(code.to_s)
          base = @messages.fetch(ref)
          changes = data.transform_keys(&:to_sym)
          validate_overlay(changes)
          @messages[ref] = base.merge(changes) do |field, lower, higher|
            field == :translations ? lower.merge(higher) : higher
          end
        end
      end

      def build(ref, entry, params, stage)
        rule = @messages.fetch(ref.to_sym)
        entry = entry.merge(error_id: rule.fetch(:rule_id),
                            message_ref: ref.to_s)
        params = rule.fetch(:slots).keys.zip(params).to_h if params.is_a?(Array)
        entry[:params] = params unless params.empty?
        Diagnostic.from_log_entry(entry, stage:)
      end

      # Both #add and channels emitting a Diagnostic directly resolve the
      # catalog here, before filtering. Explicit channel fields survive.
      def apply(diagnostic)
        ref = @refs[diagnostic.rule_id.to_s]
        diagnostic.message_ref = ref.to_s if ref
        rule = @messages[diagnostic.message_ref.to_s.to_sym] or return

        apply_policy(diagnostic, rule)
        apply_message(diagnostic, rule) if rule[:rule_id]
      end

      private

      def apply_policy(diagnostic, rule)
        diagnostic.severity ||= rule[:severity]
        diagnostic.policy ||= rule[:policy] ||
          SEVERITY_POLICY[diagnostic.severity]
      end

      def apply_message(diagnostic, rule)
        diagnostic.channel ||= rule[:channel]
        diagnostic.citation ||= rule[:citation]
        interpolate(diagnostic, rule) if diagnostic.message.to_s.empty?
      end

      def interpolate(diagnostic, rule)
        values = parameters(rule, diagnostic.params || {})
        diagnostic.params = values.transform_keys(&:to_s) unless values.empty?
        diagnostic.message = render(rule, values)
      end

      def validate_overlay(changes)
        unknown = changes.keys - %i[error translations severity policy citation]
        unknown.empty? or raise ArgumentError, "unknown fields #{unknown}"
        changes.key?(:severity) and SEVERITY_POLICY.fetch(changes[:severity])
        changes.key?(:policy) && !POLICIES.include?(changes[:policy]) and
          raise ArgumentError, "invalid catalog policy #{changes[:policy]}"
      end

      def parameters(rule, params)
        slots = rule.fetch(:slots)
        values = params.transform_keys(&:to_sym)
        slots.each do |name, type|
          values[name].is_a?(type) or
            raise ArgumentError, "#{rule[:rule_id]} expects #{type} for #{name}"
        end
        values.slice(*slots.keys)
      end

      def render(rule, values)
        translations = rule.fetch(:translations, {})
        template = translations[language] || rule.fetch(:error)
        template.gsub(/\{(\w+)\}/) { values.fetch(Regexp.last_match(1).to_sym) }
      end
    end
  end
end
