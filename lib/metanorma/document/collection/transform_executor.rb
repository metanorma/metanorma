# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Result of executing a transform declaration over a collection graph.
      class TransformExecutionResult < Lutaml::Model::Serializable
        attribute :definition_id, :string
        attribute :definition_version, :string
        attribute :graph, Graph
        attribute :nodes, InformationNode, collection: true, default: -> { [] }
        attribute :diagnostics, Diagnostic, collection: true,
                                            default: -> { [] }
        attribute :step_count, :integer

        yaml do
          map "definition_id", to: :definition_id
          map "definition_version", to: :definition_version
          map "graph", to: :graph
          map "nodes", to: :nodes
          map "diagnostics", to: :diagnostics
          map "step_count", to: :step_count
        end

        json do
          map "definition_id", to: :definition_id
          map "definition_version", to: :definition_version
          map "graph", to: :graph
          map "nodes", to: :nodes
          map "diagnostics", to: :diagnostics
          map "step_count", to: :step_count
        end

        def valid?
          diagnostics.none?(&:error?)
        end

        def errors
          diagnostics.select(&:error?)
        end
      end

      # Executes a runtime-independent TransformDefinition against a Graph.
      # Built-in steps are model operations; arbitrary computation is
      # delegated to registered typed TransformOperator implementations.
      class TransformExecutor
        BUILTIN_FUNCTIONS = %w[concat slug downcase upcase trim equals not_equals
                               contains starts_with default length].freeze

        attr_reader :definition, :registry

        def initialize(graph:, definition:, parameters: {},
                       registry: TransformRegistry.default)
          @graph = graph
          @definition = definition
          @parameters = parameters || {}
          @registry = registry || TransformRegistry.default
          @diagnostics = []
        end

        def call
          bound = bind_parameters
          validation = definition.validate(parameter_values: bound)
          diagnostics = validation.diagnostics.dup
          return empty_result(definition, @graph, diagnostics) if diagnostics.any?(&:error?)

          working_graph = graph_copy(@graph)
          current = Array(@graph.nodes)
          step_count = 0
          definition.steps.each do |step|
            step_count += 1
            result = execute_step(step, working_graph, current, bound)
            working_graph = result[:graph]
            current = result[:nodes]
            diagnostics.concat(result[:diagnostics])
            break if diagnostics.any?(&:error?)
          end

          diagnostics.concat(@diagnostics)
          TransformExecutionResult.new(
            definition_id: definition.id,
            definition_version: definition.version,
            graph: working_graph,
            nodes: current,
            diagnostics: dedupe(diagnostics),
            step_count: step_count,
          )
        end

        private

        def empty_result(defn, graph, diagnostics)
          TransformExecutionResult.new(
            definition_id: defn.id,
            definition_version: defn.version,
            graph: graph,
            nodes: [],
            diagnostics: dedupe(diagnostics),
            step_count: 0,
          )
        end

        def graph_copy(graph)
          Graph.new(
            schema_version: graph.schema_version,
            nodes: Array(graph.nodes).dup,
            relations: Array(graph.relations).dup,
            metadata: (graph.metadata || {}).dup,
          )
        end

        def execute_step(step, graph, nodes, parameters)
          case step.type.to_s
          when "select" then step_select(step, graph, parameters)
          when "filter" then step_filter(step, graph, nodes, parameters)
          when "derive_nodes" then step_derive_nodes(step, graph, nodes, parameters)
          when "derive_relations"
            step_derive_relations(step, graph, nodes, parameters)
          when "operator" then step_operator(step, graph, nodes, parameters)
          else
            {
              graph: graph,
              nodes: nodes,
              diagnostics: [diagnostic("unknown_transform_step",
                                       "Unknown transform step '#{step.type}'",
                                       "step")],
            }
          end
        end

        def step_select(step, graph, _parameters)
          entries = step.query.select(graph)
          nodes = entries.map(&:node)
          { graph: graph, nodes: nodes, diagnostics: [] }
        rescue StandardError => e
          {
            graph: graph,
            nodes: [],
            diagnostics: [diagnostic("select_step_error",
                                     "Select step failed: #{e.class}: #{e.message}",
                                     "select")],
          }
        end

        def step_filter(step, graph, nodes, parameters)
          kept = nodes.select do |node|
            truthy?(evaluate(step.condition, context(node, graph, parameters)))
          end
          { graph: graph, nodes: kept, diagnostics: [] }
        end

        def step_derive_nodes(step, graph, nodes, parameters)
          derived = []
          diagnostics = []
          nodes.each do |source|
            values = template_values(step.template, source, graph, parameters,
                                     diagnostics)
            id = values[:id].to_s
            if id.empty?
              diagnostics << diagnostic("derive_node_missing_id",
                                        "derive_nodes produced a node without id",
                                        "derive_nodes")
              next
            end
            if graph.node_by_id(id)
              diagnostics << diagnostic(
                "duplicate_node_id",
                "derive_nodes attempted to add duplicate node id '#{id}'",
                id,
              )
              next
            end
            kind = values[:kind].to_s
            if kind.empty?
              diagnostics << diagnostic("derive_node_missing_kind",
                                        "derive_nodes produced node '#{id}' without kind",
                                        id)
              next
            end
            canonical = values[:canonical].to_s
            canonical = "urn:derived:#{id}" if canonical.empty?
            variant = if step.template.inherit_variant && source.variant
                        Variant.new(**source.variant.to_scope_hash
                                             .transform_keys(&:to_sym))
                      end
            node = InformationNode.new(
              id: id,
              kind: kind,
              title: values[:title].to_s,
              identity: Identity.new(canonical: canonical, aliases: [],
                                     content_hash: nil),
              variant: variant,
              metadata: values[:metadata],
            )
            graph.add_node(node)
            derived << node
            if !step.relation_type.to_s.empty?
              graph.add_relation(Relation.new(
                                   type: step.relation_type,
                                   from: node.id,
                                   to: source.id,
                                   order: step.order,
                                   role: step.relation_role,
                                 ))
            end
          end
          { graph: graph, nodes: derived, diagnostics: diagnostics }
        end

        def template_values(template, source, graph, parameters, diagnostics)
          ctx = context(source, graph, parameters)
          metadata = {}
          template.metadata.each do |assignment|
            key = assignment.key.to_s
            next if key.empty?

            metadata[key] = evaluate(assignment.value, ctx)
          end
          {
            id: evaluate(template.id, ctx),
            kind: evaluate(template.kind, ctx),
            title: evaluate(template.title, ctx),
            canonical: evaluate(template.canonical, ctx),
            metadata: metadata,
          }
        rescue StandardError => e
          diagnostics << diagnostic("template_error",
                                    "Template evaluation failed: #{e.class}: #{e.message}",
                                    "template")
          {}
        end

        def step_derive_relations(step, graph, nodes, parameters)
          diagnostics = []
          nodes.each do |node|
            target_ref = evaluate(step.target, context(node, graph, parameters))
            next if target_ref.nil? || target_ref.to_s.empty?

            matches = graph.resolve_all(target_ref)
            if matches.empty?
              diagnostics << diagnostic(
                "unresolved_transform_relation",
                "Relation target '#{target_ref}' does not resolve",
                target_ref.to_s,
                "type" => step.relation_type.to_s,
                "from" => node.id.to_s,
              )
              next
            end
            matches.each do |target|
              graph.add_relation(Relation.new(
                                   type: step.relation_type,
                                   from: node.id,
                                   to: target.id,
                                   order: step.order,
                                   role: step.relation_role,
                                 ))
            end
          end
          { graph: graph, nodes: nodes,
            diagnostics: diagnostics }
        end

        def step_operator(step, graph, nodes, parameters)
          operator_class = registry.fetch(step.operator,
                                          version: step.operator_version)
          if operator_class.nil?
            return {
              graph: graph,
              nodes: nodes,
              diagnostics: [diagnostic(
                "unknown_transform_operator",
                "No transform operator '#{step.operator}'" \
                "#{" version #{step.operator_version}" unless step.operator_version.to_s.empty?} is registered",
                step.operator.to_s,
              )],
            }
          end
          result = operator_class.new.call(
            graph: graph,
            nodes: nodes,
            parameters: parameters,
            options: step.options || {},
          )
          result_graph = result.graph || graph
          result_nodes = Array(result.nodes).empty? ? nodes : result.nodes
          { graph: result_graph, nodes: result_nodes,
            diagnostics: Array(result.diagnostics) }
        rescue StandardError => e
          {
            graph: graph,
            nodes: nodes,
            diagnostics: [diagnostic("transform_operator_error",
                                     "Operator '#{step.operator}' failed: #{e.class}: #{e.message}",
                                     step.operator.to_s)],
          }
        end

        def context(node, graph, parameters)
          { "node" => node, "graph" => graph, "params" => parameters }
        end

        def evaluate(expression, context)
          return nil if expression.nil?

          if expression.literal?
            expression.literal
          elsif expression.path?
            resolve_path(expression.path, context)
          elsif expression.function?
            arguments = expression.arguments.map { |arg| evaluate(arg, context) }
            apply_function(expression.function, arguments)
          end
        end

        def resolve_path(path, context)
          parts = path.to_s.split(".")
          return nil if parts.empty?

          root = parts.shift
          case root
          when "node" then resolve_node_path(context["node"], parts)
          when "params" then lookup(context["params"], parts)
          when "graph" then resolve_graph_path(context["graph"], parts)
          end
        end

        def resolve_node_path(node, parts)
          return nil if node.nil? || parts.empty?

          field = parts.first
          rest = parts.drop(1)
          case field
          when "id" then node.id
          when "kind" then node.kind
          when "title" then node.title
          when "canonical", "canonical_id" then node.canonical_id
          when "content_hash" then node.content_hash
          when "aliases" then node.aliases
          when "metadata"
            if rest.empty?
              node.metadata
            else
              node.metadata_value(rest.join("."))
            end
          when "identity"
            if rest.first == "canonical"
              node.identity&.canonical
            elsif rest.first == "content_hash"
              node.identity&.content_hash
            end
          when "variant"
            return nil if rest.empty?

            node.variant_scope.public_send(rest.first) if
              Variant::FIELDS.include?(rest.first.to_sym) && node.variant_scope
          end
        end

        def resolve_graph_path(graph, parts)
          return nil if graph.nil? || parts.empty?
          return graph.metadata_value(parts.join(".")) if
            parts.first == "metadata" && graph.respond_to?(:metadata_value)

          metadata = graph.metadata || {}
          if parts.first == "metadata"
            lookup(metadata, parts.drop(1))
          end
        end

        def lookup(value, parts)
          parts.reduce(value) do |current, part|
            if current.is_a?(Hash)
              if current.key?(part)
                current[part]
              else
                current[part.to_sym]
              end
            end
          end
        end

        def apply_function(name, args)
          case name.to_s
          when "concat" then args.join
          when "slug" then Graph.slug(args.first.to_s)
          when "downcase" then args.first.to_s.downcase
          when "upcase" then args.first.to_s.upcase
          when "trim" then args.first.to_s.strip
          when "equals" then args[0].to_s == args[1].to_s
          when "not_equals" then args[0].to_s != args[1].to_s
          when "contains" then args[0].to_s.include?(args[1].to_s)
          when "starts_with" then args[0].to_s.start_with?(args[1].to_s)
          when "default"
            value = args.first
            value.nil? || value.to_s.empty? ? args[1] : value
          when "length" then args.first.to_s.length
          else
            @diagnostics << diagnostic(
              "unknown_transform_function",
              "Unknown transform function '#{name}'",
              name.to_s,
            )
            nil
          end
        end

        def truthy?(value)
          return false if value.nil? || value == false
          return value if value == true
          return false if %w[false 0 nil].include?(value.to_s.strip.downcase)
          return false if value.to_s.empty?

          true
        end

        def bind_parameters
          values = {}
          @parameters.each do |key, value|
            values[key.to_s] = value
          end
          definition.parameters.each do |parameter|
            name = parameter.name.to_s
            next unless !values.key?(name) || values[name].nil?

            values[name] = parameter.default unless parameter.default.nil?
          end
          definition.parameters.each_with_object(values) do |parameter, result|
            name = parameter.name.to_s
            next unless result.key?(name) && !result[name].nil?

            result[name] = coerce_parameter(result[name], parameter.type.to_s)
          end
        end

        def coerce_parameter(value, type)
          case type
          when "integer" then value.to_i
          when "number" then value.to_f
          when "boolean"
            %w[true 1 yes].include?(value.to_s.strip.downcase)
          else value
          end
        end

        def diagnostic(code, message, subject, details = {})
          Diagnostic.new(code: code, severity: "error", message: message,
                         subject: subject.to_s, details: details)
        end

        def info_diagnostic(code, message, subject)
          Diagnostic.new(code: code, severity: "info", message: message,
                         subject: subject.to_s)
        end

        def dedupe(diagnostics)
          seen = {}
          diagnostics.each_with_object([]) do |item, result|
            key = [item.code.to_s, item.subject.to_s, item.message.to_s]
            next if seen[key]

            seen[key] = true
            result << item
          end
        end

        attr_reader :graph
      end
    end
  end
end
