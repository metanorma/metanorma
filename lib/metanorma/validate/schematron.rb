# frozen_string_literal: true

require "lutaml/model/validation/rule"
require "lutaml/model/validation/issue"
require_relative "../document/site_model/model_walker"

module Metanorma
  module Standoc
    class Validate
      module Schematron
        class Declaration < Lutaml::Model::Serializable
          attribute :id, :string
          attribute :context, :string, collection: true
          attribute :except_under, :string, collection: true
          attribute :when_present, :string
          attribute :required, :string
          attribute :code, :string
          attribute :message, :string
          attribute :severity, :string

          yaml do
            map "id", to: :id
            map "context", to: :context
            map "except_under", to: :except_under
            map "when_present", to: :when_present
            map "required", to: :required
            map "code", to: :code
            map "message", to: :message
            map "severity", to: :severity
          end
        end

        class RuleSet < Lutaml::Model::Serializable
          attribute :rules, Declaration, collection: true

          yaml do
            map "rules", to: :rules
          end

          def interpreted_rules
            rules.map { |rule| Rule.new(rule) }
          end
        end

        # Each declaration becomes a Lutaml rule. The context is a typed
        # document node, and the location is its semantic id when available.
        class Rule < Lutaml::Model::Validation::Rule
          attr_reader :contexts, :except_under

          def initialize(declaration)
            super()
            @rule = declaration
            @contexts = model_classes(declaration.context)
            @except_under = model_classes(declaration.except_under)
          end

          def code
            @rule.code
          end

          def id
            @rule.id
          end

          def severity
            @rule.severity
          end

          def applicable?(node)
            contexts.include?(node.class) && !excluded?(node) &&
              (!@rule.when_present || present?(node, @rule.when_present))
          end

          def check(node)
            return [] unless applicable?(node)
            return [] if present?(node, @rule.required)

            [issue(@rule.message, location: enclosing_id(node))]
          end

          private

          def model_classes(names)
            Array(names).uniq.map { |name| Object.const_get(name, false) }
          end

          def enclosing_id(node)
            while node
              return node.id if node.respond_to?(:id) && node.id

              node = node.lutaml_parent
            end
            nil
          end

          def present?(node, attribute)
            node.class.attributes.fetch(attribute.to_sym)
            value = node.public_send(attribute)
            value.respond_to?(:empty?) ? !value.empty? : !value.nil?
          end

          def excluded?(node)
            return false if except_under.empty?

            parent = node.lutaml_parent
            while parent
              return true if except_under.include?(parent.class)

              parent = parent.lutaml_parent
            end
            false
          end
        end

        # Content validation runs before schema validation. A flavor wrapper
        # or misplaced block can be absent from its parent's XML mapping.
        # Keep the source alongside the model and resume deserialization at
        # the next known type, including ancestors used by except_under.
        class ModelReader
          def initialize(rules, root_class)
            @types = {}
            classes = rules.flat_map { |r| r.contexts + r.except_under }
            [root_class, *classes].uniq.each do |klass|
              @types[klass.mappings_for(:xml).root_element] ||= klass
            end
            @mappings = {}
          end

          def each_node(root, &)
            return enum_for(:each_node, root) unless block_given?

            visit(root, nil, nil, &)
          end

          private

          def visit(source, model, parent, &block)
            model ||= fragment(source, parent)
            yield model, source if model

            indices = Hash.new(0)
            source.elements.each do |element|
              name = element.name
              child = mapped_child(model, name, indices[name]) if model
              indices[name] += 1
              visit(element, child, model || parent, &block)
            end
          end

          def mapped_child(model, name, index)
            mapping = @mappings[model.class] ||=
              model.class.mappings_for(:xml).elements.to_h do |m|
                [m.name, m.to]
              end
            attribute = mapping[name] or return
            child = Array(model.public_send(attribute))[index]
            child if child.is_a?(Lutaml::Model::Serializable)
          end

          def fragment(source, parent)
            klass = @types[source.name] or return
            model = klass.from_xml(source.to_xml)
            model.lutaml_parent = parent
            model
          end
        end

        def schematron_rules
          @schematron_rules ||= begin
            yaml = File.read(File.join(__dir__, "rules.yaml"))
            RuleSet.from_yaml(yaml).interpreted_rules
          end
        end

        def schematron_validate(root)
          rules = schematron_rules
          reader = ModelReader.new(rules, schematron_root_class(root))
          nodes = reader.each_node(root)
          schematron_findings(nodes, rules).each do |finding, source|
            @log.add(finding.code, source, params: [finding.message])
          end
        end

        # Flavor roots share the metanorma tag. Select the document's model
        # before considering any rule contexts with that same XML mapping.
        def schematron_root_class(root)
          flavors = [root["flavor"], @conv.backend, validation_flavor]
          flavors.compact.uniq.each do |flavor|
            model = Metanorma::Core::Flavors.model_root_class_for(flavor)
            return model if model
          end
          Document::Root
        end
        private :schematron_root_class

        def schematron_diagnostics(model)
          walker = Metanorma::Document::SiteModel::ModelWalker
          nodes = walker.each_node(model)
          schematron_findings(nodes, schematron_rules).map(&:first)
        end

        def rules_by_type(rules)
          by_type = Hash.new { |hash, type| hash[type] = [] }
          rules.each do |rule|
            rule.contexts.each { |type| by_type[type] << rule }
          end
          by_type
        end
        private :rules_by_type

        # Dispatch by model class in one pass. Emit in declaration order,
        # preserving document order across a rule's different contexts.
        def schematron_findings(nodes, rules)
          by_type = rules_by_type(rules)
          results = rules.to_h { |rule| [rule, []] }
          nodes.each do |node, source|
            by_type[node.class].each do |rule|
              rule.check(node).each { |issue| results[rule] << [issue, source] }
            end
          end
          results.values.flatten(1)
        end
        private :schematron_findings
      end
    end
  end
end
