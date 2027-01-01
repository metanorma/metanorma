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
          attribute :allowed_values, Lutaml::Model::Type::Value,
                    collection: true
          attribute :code, :string
          attribute :message, :string
          attribute :severity, :string

          yaml do
            map "id", to: :id
            map "context", to: :context
            map "except_under", to: :except_under
            map "when_present", to: :when_present
            map "required", to: :required
            map "allowed_values", to: :allowed_values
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
            @allowed = allowed_list(declaration.allowed_values)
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

          # A value rule reads the whole element, so it asks nothing of the
          # partial one that presence rules share.
          def fields
            return [] if reads_values?

            [@rule.when_present, @rule.required].compact.map(&:to_sym)
          end

          def reads_values?
            !@allowed.nil?
          end

          def applicable?(node)
            contexts.include?(node.class) && !excluded?(node) &&
              (!@rule.when_present || present?(node, @rule.when_present))
          end

          def check(node)
            return [] unless applicable?(node)

            messages(node).map do |message|
              issue(message, location: enclosing_id(node))
            end
          end

          private

          def allowed_list(values)
            return unless values

            unless reports_value? && !values.empty? && values.all?(String)
              raise ArgumentError, "Rule #{id}: allowed_values needs a list " \
                                   "of strings, %s in the message, and a " \
                                   "required text field"
            end
            values.map(&:strip)
          end

          def reports_value?
            @rule.required && @rule.message.to_s.include?("%s") &&
              contexts.all? { |context| text_field?(context) }
          end

          # A string, or an element whose content is one. The model converts
          # other types, so their value is no longer what the document says.
          # The context's own content comes in fragments, not as one value.
          def text_field?(context)
            field = @rule.required.to_sym
            own_content = context.mappings_for(:xml).content_mapping&.to
            own_content != field &&
              text_type?(context.attributes.fetch(field).type)
          end

          def text_type?(type)
            if type <= Lutaml::Model::Serializable
              content = type.mappings_for(:xml).content_mapping or return false
              type = type.attributes.fetch(content.to).type
            end
            type <= Lutaml::Model::Type::String
          end

          def messages(node)
            found = present?(node, @rule.required)
            return found ? [] : [@rule.message] unless @allowed

            values = unlisted(node, found)
            return [] if values.empty?

            # One finding per element: diagnostics merge any further ones.
            [@rule.message.gsub("%s") { values.join(", ") }]
          end

          # A missing field is reported whatever the list holds.
          def unlisted(node, found)
            return [""] unless found

            values = [node.public_send(@rule.required)].flatten
            (values.map { |value| text(value) } - @allowed).uniq
          end

          # An element's own text: inline markup children are not compared.
          def text(value)
            if value.is_a?(Lutaml::Model::Serializable)
              content = value.class.mappings_for(:xml).content_mapping
              value = Array(value.public_send(content.to)).join
            end
            value.to_s.strip
          end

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

        # Parses one element as the full document parser does. The wrapper
        # also reads types that only exist inside a parent.
        class WholeElement
          SKIPPED = /(<!\[CDATA\[.*?\]\]>)|<!--.*?-->|<\?.*?\?>/m

          def initialize
            @wrappers = {}
            @wholes = {}.compare_by_identity
          end

          def findings(rule, node, source)
            checked = rule.check(node_for(rule, node, source))
            checked.map { |issue| [issue, source] }
          end

          private

          # The whole element for a value rule read from XML, otherwise the
          # node as given.
          def node_for(rule, node, source)
            return node unless source && rule.reads_values?

            @wholes[node] ||= read(node, source)
          end

          def read(node, source)
            type = node.class
            wrapper = @wrappers[[type, source.name]] ||= wrap(type, source.name)
            # The parser loses the text of a string split by a comment or a
            # processing instruction. CDATA keeps anything that looks alike.
            xml = source.to_xml.gsub(SKIPPED) { Regexp.last_match(1) }
            whole = wrapper
              .from_xml("<wrapper#{namespaces(source)}>#{xml}</wrapper>").element
            whole.lutaml_parent = node.lutaml_parent
            whole
          end

          # The prefixes declared further up, which the element's own XML
          # leaves out: without them <o:license> would read as <license>.
          def namespaces(source)
            source.in_scope_namespaces.filter_map do |ns|
              next if ns.prefix == "xml"

              name = ns.prefix.to_s.empty? ? "xmlns" : "xmlns:#{ns.prefix}"
              " #{name}=#{ns.uri.to_s.encode(xml: :attr)}"
            end.join
          end

          def wrap(type, name)
            Class.new(Lutaml::Model::Serializable) do
              attribute :element, type
              xml do
                element "wrapper"
                map_element name, to: :element
              end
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
          reader = WholeElement.new
          nodes.each do |node, source|
            by_type[node.class].each do |rule|
              results[rule].concat(reader.findings(rule, node, source))
            end
          end
          results.values.flatten(1)
        end
        private :schematron_findings
      end
    end
  end
end
