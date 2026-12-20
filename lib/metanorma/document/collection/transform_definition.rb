# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Parameter declaration for a runtime-neutral transform definition.
      class TransformParameter < Lutaml::Model::Serializable
        TYPES = %w[string integer number boolean list map].freeze

        attribute :name, :string
        attribute :type, :string, default: "string"
        attribute :required, :boolean, default: false
        attribute :default, :string
        attribute :description, :string

        yaml do
          map "name", to: :name
          map "type", to: :type
          map "required", to: :required
          map "default", to: :default
          map "description", to: :description
        end

        json do
          map "name", to: :name
          map "type", to: :type
          map "required", to: :required
          map "default", to: :default
          map "description", to: :description
        end

        def validate
          diagnostics = []
          if name.to_s.empty?
            diagnostics << diagnostic("invalid_parameter",
                                      "Transform parameter has no name", "")
          end
          unless TYPES.include?(type.to_s)
            diagnostics << diagnostic(
              "invalid_parameter",
              "Parameter '#{name}' has unknown type '#{type}'",
              name.to_s,
            )
          end
          ValidationResult.new(diagnostics: diagnostics)
        end

        private

        def diagnostic(code, message, subject)
          Diagnostic.new(
            code: code,
            severity: "error",
            message: message,
            subject: subject.to_s,
          )
        end
      end

      # One declarative step in a transform pipeline. Steps are data:
      # selection/query, filter expression, node derivation, relation
      # derivation, or a reference to a registered typed operator.
      class TransformStep < Lutaml::Model::Serializable
        include HashDefaults

        TYPES = %w[select filter derive_nodes derive_relations operator].freeze

        attribute :type, :string
        attribute :query, NodeQuery
        attribute :condition, TransformExpression
        attribute :template, TransformTemplate
        attribute :relation_type, :string, default: "derived-from"
        attribute :relation_role, :string
        attribute :target, TransformExpression
        attribute :order, :integer
        attribute :operator, :string
        attribute :operator_version, :string
        hash_attribute :options

        yaml do
          map "type", to: :type
          map "query", to: :query
          map "condition", to: :condition
          map "template", to: :template
          map "relation_type", to: :relation_type
          map "relation_role", to: :relation_role
          map "target", to: :target
          map "order", to: :order
          map "operator", to: :operator
          map "operator_version", to: :operator_version
          map "options", to: :options
        end

        json do
          map "type", to: :type
          map "query", to: :query
          map "condition", to: :condition
          map "template", to: :template
          map "relation_type", to: :relation_type
          map "relation_role", to: :relation_role
          map "target", to: :target
          map "order", to: :order
          map "operator", to: :operator
          map "operator_version", to: :operator_version
          map "options", to: :options
        end

        def validate
          diagnostics = []
          unless TYPES.include?(type.to_s)
            diagnostics << diagnostic(
              "invalid_step", "Unknown transform step type '#{type}'", step_label
            )
            return ValidationResult.new(diagnostics: diagnostics)
          end
          case type.to_s
          when "select" then validate_select(diagnostics)
          when "filter" then validate_filter(diagnostics)
          when "derive_nodes" then validate_derive_nodes(diagnostics)
          when "derive_relations" then validate_derive_relations(diagnostics)
          when "operator" then validate_operator(diagnostics)
          end
          ValidationResult.new(diagnostics: diagnostics)
        end

        private

        def validate_select(diagnostics)
          if query.nil?
            diagnostics << diagnostic("invalid_step",
                                      "Select step has no query", step_label)
            return
          end
          diagnostics.concat(query.validate_structure.diagnostics)
        end

        def validate_filter(diagnostics)
          if condition.nil?
            diagnostics << diagnostic("invalid_step",
                                      "Filter step has no condition", step_label)
            return
          end
          diagnostics.concat(condition.validate.diagnostics)
        end

        def validate_derive_nodes(diagnostics)
          if template.nil?
            diagnostics << diagnostic("invalid_step",
                                      "derive_nodes step has no template", step_label)
            return
          end
          diagnostics.concat(template.validate.diagnostics)
        end

        def validate_derive_relations(diagnostics)
          if relation_type.to_s.empty?
            diagnostics << diagnostic("invalid_step",
                                      "derive_relations step has no relation_type",
                                      step_label)
          end
          if target.nil?
            diagnostics << diagnostic("invalid_step",
                                      "derive_relations step has no target",
                                      step_label)
            return
          end
          diagnostics.concat(target.validate.diagnostics)
        end

        def validate_operator(diagnostics)
          if operator.to_s.empty?
            diagnostics << diagnostic("invalid_step",
                                      "operator step has no operator name", step_label)
          end
        end

        def step_label
          type.to_s.empty? ? "step" : type.to_s
        end

        def diagnostic(code, message, subject)
          Diagnostic.new(
            code: code,
            severity: "error",
            message: message,
            subject: subject.to_s,
          )
        end
      end

      # A named, versioned, runtime-independent transform declaration.
      # The file contains typed steps and expressions; no executable code.
      class TransformDefinition < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :version, :string, default: "1"
        attribute :api_version, :string, default: "1"
        attribute :description, :string
        attribute :input, :string, default: "collection-graph"
        attribute :output, :string, default: "collection-graph"
        attribute :parameters, TransformParameter, collection: true,
                                                   default: -> { [] }
        attribute :steps, TransformStep, collection: true,
                                         default: -> { [] }

        yaml do
          map "id", to: :id
          map "version", to: :version
          map "api_version", to: :api_version
          map "description", to: :description
          map "input", to: :input
          map "output", to: :output
          map "parameters", to: :parameters
          map "steps", to: :steps
        end

        json do
          map "id", to: :id
          map "version", to: :version
          map "api_version", to: :api_version
          map "description", to: :description
          map "input", to: :input
          map "output", to: :output
          map "parameters", to: :parameters
          map "steps", to: :steps
        end

        def parameter(name)
          parameters.find { |item| item.name.to_s == name.to_s }
        end

        def validate(parameter_values: nil)
          diagnostics = []
          if id.to_s.empty?
            diagnostics << diagnostic("invalid_transform",
                                      "Transform has no id", "transform")
          end
          if %w[collection-graph].include?(input.to_s) == false
            diagnostics << diagnostic(
              "unsupported_transform_input",
              "Transform '#{id}' declares unsupported input '#{input}'",
              id.to_s,
            )
          end
          if %w[collection-graph].include?(output.to_s) == false
            diagnostics << diagnostic(
              "unsupported_transform_output",
              "Transform '#{id}' declares unsupported output '#{output}'",
              id.to_s,
            )
          end
          diagnostics.concat(parameter_diagnostics)
          diagnostics.concat(step_diagnostics)
          diagnostics.concat(required_parameter_diagnostics(parameter_values)) if parameter_values
          ValidationResult.new(diagnostics: diagnostics)
        end

        private

        def parameter_diagnostics
          diagnostics = []
          seen = {}
          parameters.each do |parameter|
            diagnostics.concat(parameter.validate.diagnostics)
            name = parameter.name.to_s
            next if name.empty?

            if seen[name]
              diagnostics << diagnostic(
                "duplicate_parameter",
                "Transform '#{id}' declares parameter '#{name}' more than once",
                name,
              )
            end
            seen[name] = true
          end
          diagnostics
        end

        def step_diagnostics
          diagnostics = []
          if steps.empty?
            diagnostics << diagnostic("invalid_transform",
                                      "Transform '#{id}' has no steps", id.to_s)
          end
          steps.each_with_index do |step, index|
            step_diagnostics = step.validate.diagnostics
            step_diagnostics.each do |item|
              item.subject = "step[#{index}]:#{item.subject}" if item.respond_to?(:subject=)
            end
            diagnostics.concat(step_diagnostics)
          end
          diagnostics
        end

        def required_parameter_diagnostics(parameter_values)
          diagnostics = []
          provided = parameter_values.transform_keys(&:to_s)
          parameters.each do |parameter|
            next unless parameter.required
            next if provided.key?(parameter.name.to_s)

            diagnostics << diagnostic(
              "missing_transform_parameter",
              "Transform '#{id}' requires parameter '#{parameter.name}'",
              parameter.name.to_s,
              { "parameter" => parameter.name.to_s },
            )
          end
          diagnostics
        end

        def diagnostic(code, message, subject, details = {})
          Diagnostic.new(
            code: code,
            severity: "error",
            message: message,
            subject: subject.to_s,
            details: details,
          )
        end
      end
    end
  end
end
