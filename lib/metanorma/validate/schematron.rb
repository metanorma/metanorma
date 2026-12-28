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
          def initialize(declaration)
            super()
            @rule = declaration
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

          def contexts
            @rule.context
          end

          def applicable?(node)
            contexts.include?(node.class.name) && !excluded?(node) &&
              (!@rule.when_present || present?(node, @rule.when_present))
          end

          def check(node)
            return [] unless applicable?(node)
            return [] if present?(node, @rule.required)

            [issue(@rule.message, location: enclosing_id(node))]
          end

          private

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
            return false if @rule.except_under.nil? || @rule.except_under.empty?

            parent = node.lutaml_parent
            while parent
              return true if @rule.except_under.include?(parent.class.name)

              parent = parent.lutaml_parent
            end
            false
          end
        end

        def schematron_rules
          @schematron_rules ||= begin
            yaml = File.read(File.join(__dir__, "rules.yaml"))
            RuleSet.from_yaml(yaml).interpreted_rules
          end
        end

        # Section and colophon fragments are also passed directly to
        # content checks. Give them their usual document parent.
        def schematron_model(root)
          xml = root.to_xml
          if %w[sections colophon].include?(root.name)
            xml = "<metanorma>#{xml}</metanorma>"
          end
          Document::Root.from_xml(xml)
        end
        private :schematron_model

        def schematron_validate(root)
          findings = schematron_findings(schematron_model(root))
          return if findings.empty?

          locations = finding_locations(root, findings)
          findings.each do |finding, node|
            source = finding_source(node, locations[finding.location] || root)
            @log.add(finding.code, source, params: [finding.message])
          end
        end

        # Recover the original log context and source line only after
        # the model rules have decided which nodes failed.
        def finding_locations(root, findings)
          locations = findings.to_h { |finding, _node| [finding.location, nil] }
          root.traverse do |node|
            next unless node.element?

            id = node["id"]
            locations[id] = node if id && locations.key?(id)
          end
          locations
        end
        private :finding_locations

        # An id locates the enclosing block. Follow the mapped children
        # back down to the asset so siblings keep distinct lines and context.
        def finding_source(node, source)
          return source if node.respond_to?(:id) && node.id

          parent = node.lutaml_parent
          return source unless parent

          container = finding_source(parent, source)
          name, index = child_position(parent, node)
          return container unless name

          elements = container.elements.select { |e| e.name == name }
          elements.fetch(index, container)
        end
        private :finding_source

        def child_position(parent, node)
          parent.class.mappings_for(:xml).elements.each do |mapping|
            siblings = Array(parent.public_send(mapping.to))
            index = siblings.index { |child| child.equal?(node) }
            return [mapping.name, index] if index
          end
          nil
        end
        private :child_position

        def schematron_diagnostics(model)
          schematron_findings(model).map(&:first)
        end

        def schematron_findings(model)
          walker = Metanorma::Document::SiteModel::ModelWalker
          nodes = walker.each_node(model).group_by { |node| node.class.name }
          schematron_rules.flat_map do |rule|
            rule.contexts.flat_map do |context|
              nodes.fetch(context, []).flat_map do |node|
                rule.check(node).map { |finding| [finding, node] }
              end
            end
          end
        end
        private :schematron_findings
      end
    end
  end
end
