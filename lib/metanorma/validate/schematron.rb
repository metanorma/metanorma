# frozen_string_literal: true

require "lutaml/model/validation/rule"
require "lutaml/model/validation/issue"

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

          def fields
            [@rule.when_present, @rule.required].compact.map(&:to_sym)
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

        # Both rule contexts and their fields belong to the document
        # vocabulary. Stop at embedded XML even when local names match.
        def self.each_document_child(source)
          namespace = source.namespace&.href
          source.elements.each do |child|
            yield child if child.namespace&.href == namespace
          end
        end

        # Presence checks only need a typed child, never its descendants or
        # payload (notably embedded image data). Leave scalar content and
        # custom mappings to Lutaml's normal deserializer.
        class Projection
          def initialize(type, fields)
            @type = type
            mapping = type.mappings_for(:xml)
            @attributes = mapping.attributes.select do |m|
              m.to == :id || fields.include?(m.to)
            end
            @children = child_fields(mapping, fields)
            @full = (fields - @attributes.map(&:to) - @children.values).any?
          end

          def read(source)
            return @type.from_xml(source.to_xml) if @full

            model = @type.allocate_for_deserialization
            @attributes.each do |m|
              value = source[m.name]
              model.public_send("#{m.to}=", value) if value
            end
            read_children(source, model) unless @children.empty?
            model
          end

          private

          def child_fields(mapping, fields)
            mapping.elements.each_with_object({}) do |m, children|
              next unless fields.include?(m.to)

              type = @type.attributes.fetch(m.to).type
              children[m.name] = m.to if type <= Lutaml::Model::Serializable
            end
          end

          def read_children(source, model)
            remaining = @children.dup
            Schematron.each_document_child(source) do |child|
              field = remaining.delete(child.name) or next

              attr = @type.attributes.fetch(field)
              value = attr.type.allocate_for_deserialization
              model.public_send("#{field}=", attr.collection? ? [value] : value)
              break if remaining.empty?
            end
          end
        end

        # Follow the flavor's mappings without instantiating unrelated
        # nodes. At an unmapped wrapper, resume at the next known type.
        class ModelReader
          def initialize(rules, root_class)
            @namespace = root_class.mappings_for(:xml).namespace_uri
            @projections = projection_fields(rules).to_h do |type, fields|
              [type, Projection.new(type, fields)]
            end
            @types = {}
            [root_class, *@projections.keys].each do |type|
              @types[type.mappings_for(:xml).root_element] ||= type
            end
            @mappings = {}
          end

          def each_node(root, &)
            return enum_for(:each_node, root) unless block_given?

            # Content validation normally precedes namespace declaration.
            namespace = root.namespace&.href
            return if namespace && namespace != @namespace

            visit(root, @types[root.name], nil, &)
          end

          private

          def projection_fields(rules)
            classes = rules.flat_map { |r| r.contexts + r.except_under }
            fields = classes.to_h { |type| [type, []] }
            rules.each do |rule|
              rule.contexts.each { |type| fields[type].concat(rule.fields) }
            end
            fields
          end

          def visit(source, type, parent, &block)
            if (model = @projections[type]&.read(source))
              model.lutaml_parent = parent
              yield model, source
              parent = model
            end

            Schematron.each_document_child(source) do |element|
              child = mapped_type(type, element.name) || @types[element.name]
              visit(element, child, parent, &block)
            end
          end

          def mapped_type(type, name)
            return unless type

            mapping = @mappings[type] ||= child_attributes(type)
            child = attribute_type(type, mapping[name])
            child if child.is_a?(Class) && child <= Lutaml::Model::Serializable
          end

          # Embedded vocabularies (MathML in stem) declare their child
          # types in their own register, not in the default context.
          def attribute_type(type, attribute)
            attribute&.type
          rescue Lutaml::Model::UnknownTypeError
            attribute.type(type.lutaml_default_register)
          end

          def child_attributes(type)
            attributes = type.attributes
            type.mappings_for(:xml).elements.to_h do |m|
              [m.name, attributes[m.to]]
            end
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

        # A flavor names its own Schematron file here, relative to the
        # directory of the file that defines this method. Its rules read the
        # unqualified tree, so they name elements without a namespace prefix.
        def schematron_file
          nil
        end

        def schematron_file_validate(doc)
          schematron_file or return
          svrl = schematron_report(doc)
          svrl.xpath("//*[local-name() = 'failed-assert' or " \
                     "local-name() = 'successful-report']").each do |finding|
            # The log reads " :: " as the start of a context string.
            @log.add("STANDOC_80",
                     schematron_element(doc, finding["location"]),
                     params: [finding.text.strip.gsub(/ ::(?= )/, ":")])
          end
        end

        # A rule can match a text or comment node, which the log cannot
        # locate: take the element holding it. Leptris gives "/text()" alone
        # for an attribute, so that finding has no position.
        def schematron_element(doc, location)
          path = location.sub(%r{/(@[^/]+|(text|comment)\(\)(\[\d+\])?)\z}, "")
          path.empty? ? nil : doc.at(path)
        end
        private :schematron_element

        def schematron_report(doc)
          path = schematron_path
          schema = Leptris::XML::Schematron.parse(File.read(path))
          report = schema.validate(Leptris::XML.parse(to_xml(doc)))
          report.is_a?(String) and raise Leptris::XML::Error, report
          report
        rescue SystemCallError, Leptris::XML::Error => e
          @conv.clean_abort("Schematron validation with #{path} failed " \
                            "with error: #{e.message}", doc)
        end
        private :schematron_report

        def schematron_path
          source = method(:schematron_file).source_location.first
          File.expand_path(schematron_file, File.dirname(source))
        end
        private :schematron_path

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
