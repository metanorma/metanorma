# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Runtime-neutral value expression used by declarative transforms.
      # An expression is one of: a literal scalar, a path into the execution
      # context (node / params / graph metadata), or a call to a named pure
      # built-in function over argument expressions. No arbitrary code is
      # represented here.
      class TransformExpression < Lutaml::Model::Serializable
        attribute :literal, :string
        attribute :path, :string
        attribute :function, :string
        attribute :arguments, TransformExpression, collection: true,
                                                   default: -> { [] }

        yaml do
          map "literal", to: :literal
          map "path", to: :path
          map "function", to: :function
          map "arguments", to: :arguments
        end

        json do
          map "literal", to: :literal
          map "path", to: :path
          map "function", to: :function
          map "arguments", to: :arguments
        end

        def literal?
          !literal.nil?
        end

        def path?
          !path.to_s.empty?
        end

        def function?
          !function.to_s.empty?
        end

        def validate
          diagnostics = []
          forms = [literal?, path?, function?].count(true)
          if forms != 1
            diagnostics << diagnostic(
              "invalid_expression",
              "Expression must declare exactly one of literal, path or function",
              object_label,
            )
          end
          if function? && arguments.nil?
            diagnostics << diagnostic(
              "invalid_expression",
              "Function expression '#{function}' has no arguments collection",
              object_label,
            )
          end
          arguments.each { |argument| diagnostics.concat(argument.validate.diagnostics) }
          ValidationResult.new(diagnostics: diagnostics)
        end

        private

        def object_label
          path || function || literal.to_s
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

      # Key/value expression binding for derived-node metadata.
      class TransformAssignment < Lutaml::Model::Serializable
        attribute :key, :string
        attribute :value, TransformExpression

        yaml do
          map "key", to: :key
          map "value", to: :value
        end

        json do
          map "key", to: :key
          map "value", to: :value
        end
      end

      # Declarative node template used by derive_nodes steps.
      class TransformTemplate < Lutaml::Model::Serializable
        attribute :id, TransformExpression
        attribute :kind, TransformExpression
        attribute :title, TransformExpression
        attribute :canonical, TransformExpression
        attribute :metadata, TransformAssignment, collection: true,
                                                  default: -> { [] }
        attribute :inherit_variant, :boolean, default: true

        yaml do
          map "id", to: :id
          map "kind", to: :kind
          map "title", to: :title
          map "canonical", to: :canonical
          map "metadata", to: :metadata
          map "inherit_variant", to: :inherit_variant
        end

        json do
          map "id", to: :id
          map "kind", to: :kind
          map "title", to: :title
          map "canonical", to: :canonical
          map "metadata", to: :metadata
          map "inherit_variant", to: :inherit_variant
        end

        def validate
          diagnostics = []
          if id.nil?
            diagnostics << diagnostic("invalid_template",
                                      "Node template has no id expression", "template")
          end
          if kind.nil?
            diagnostics << diagnostic("invalid_template",
                                      "Node template has no kind expression", "template")
          end
          diagnostics.concat(id.validate.diagnostics) if id
          diagnostics.concat(kind.validate.diagnostics) if kind
          diagnostics.concat(title.validate.diagnostics) if title
          diagnostics.concat(canonical.validate.diagnostics) if canonical
          metadata.each do |assignment|
            if assignment.key.to_s.empty?
              diagnostics << diagnostic("invalid_template",
                                        "Metadata assignment has no key", "template")
            end
            diagnostics.concat(assignment.value.validate.diagnostics) if assignment.value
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
    end
  end
end
