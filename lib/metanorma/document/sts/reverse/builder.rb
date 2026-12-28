# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Reverse
        # Shared wiring for reverse builder steps. Every collaborator
        # accessor goes through the {Context}, which resolves classes
        # through the profile's structure-hook registry.
        class Builder
          # Candidate target attributes per block kind, tried in order.
          # The Metanorma models name their block slots differently by
          # container (e.g. a section's paragraphs are +paragraphs+, a
          # note's are +content+, a dd's are +p+).
          KIND_ATTRIBUTES = {
            paragraph: %i[paragraphs p content],
            unordered_list: %i[unordered_lists ul list],
            ordered_list: %i[ordered_lists ol list],
            table: %i[tables table],
            figure: %i[figures figure],
            formula: %i[formulas formula],
            note: %i[notes note],
            example: %i[examples example],
            sourcecode: %i[sourcecode_blocks sourcecode],
            quote: %i[quote_blocks quote],
            definition_list: %i[definition_lists dl],
            clause: %i[clause subsections clauses],
          }.freeze

          attr_reader :context

          def initialize(context)
            @context = context
          end

          def adapter
            context.adapter
          end

          def inline_builder
            context.inline_builder
          end

          def block_builder
            context.block_builder
          end

          # Append a built block model onto +target+ at the slot the
          # target's class declares for +kind+.
          def append_block(target, model, kind)
            return target if model.nil?

            attr = block_attribute(target, kind)
            target.public_send(attr, model) if attr
            target
          end

          def block_attribute(target, kind)
            candidates = KIND_ATTRIBUTES.fetch(kind) { [kind.to_sym] }
            candidates.find { |name| target.class.attributes.key?(name) }
          end

          # Read a typed attribute off a model, nil when the model is
          # absent or does not declare it (NISO and ISO STS shapes
          # differ in places).
          def field(obj, name)
            return nil if obj.nil?
            return nil unless obj.is_a?(Lutaml::Model::Serializable)
            return nil unless obj.class.attributes.key?(name)

            obj.public_send(name)
          end

          def present?(value)
            return false if value.nil?
            return true if value.is_a?(Lutaml::Model::Serializable)

            !value.to_s.strip.empty?
          end

          # Normalize a typed attribute that may be singular or a
          # collection into an Array.
          def list_of(value)
            return [] if value.nil?
            return value if value.is_a?(Array)

            [value]
          end
        end
      end
    end
  end
end
