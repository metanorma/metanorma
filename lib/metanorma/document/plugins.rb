# frozen_string_literal: true

require "ceradoc"
require "ceradoc/metanorma"
require "liquid"

module Metanorma
  module Document
    # A flavor supplies its own registrations to Builder.build or Builder.parse.
    # Resolvers receive the original CoreModel block and its build context.
    #
    #   api = Metanorma::Document::Plugins
    #   plugins = api.new
    #   plugins.register_data_binding(:molecule) do |node|
    #     { source: node.content, structure: node.attr("structure") }
    #   end
    #   plugins.register_block_resolver(:chem) do |node, context|
    #     type = Metanorma::Document::Components::AncillaryBlocks::FormulaBlock
    #     formula = type.new(id: context.id)
    #     api.bind_data(formula, :chem, context.data(:molecule, node))
    #   end
    #   source = "= T\n\n== S\n\n[chem,structure=water]\n----\nH2O\n----\n"
    #   root = Ceradoc::Metanorma::Builder.parse(source, plugins: plugins)
    #   formula = root.sections.clause.first.formulas.first
    #   api.data_for(formula, :chem) # => { source: "H2O", structure: "water" }
    class Plugins
      def initialize
        @resolvers = {}
        @bindings = {}
      end

      def register_block_resolver(style, resolver = nil, &block)
        register(@resolvers, style, resolver || block)
      end

      def register_data_binding(name, loader = nil, &block)
        register(@bindings, name, loader || block)
      end

      def resolver_for(node)
        return unless node.is_a?(Ceradoc::CoreModel::Block)

        style = node.metadata("style") || node.attr("style")
        @resolvers[style]
      end

      def registered_style?(style)
        @resolvers.key?(style)
      end

      def data(name, ...)
        @bindings.fetch(name.to_s).call(...)
      end

      # Keep engine objects on the component for the plugin's serializer.
      # They need not be strings or part of the standard XML vocabulary.
      def self.bind_data(component, name, value)
        component.extend(BoundData) unless component.is_a?(BoundData)
        component.plugin_data[name.to_s] = value
        component
      end

      def self.data_for(component, name)
        component.plugin_data[name.to_s] if component.is_a?(BoundData)
      end

      private

      def register(table, name, callable)
        key = name.to_s
        raise ArgumentError, "Missing plugin name" if key.empty?
        unless callable.respond_to?(:call)
          raise ArgumentError, "Expected a callable for #{key}"
        end
        raise ArgumentError, "Already registered: #{key}" if table.key?(key)

        table[key] = callable
      end

      module BoundData
        def plugin_data
          @plugin_data ||= {}
        end
      end

      Context = Struct.new(:plugins, :root, :parent, :path, :id,
                           keyword_init: true) do
        def data(...)
          plugins.data(...)
        end

        # Loaders own file formats and can return Liquid drops or Lutaml models.
        def render(template, **bindings)
          assigns = bindings.transform_keys(&:to_s)
          Liquid::Template.parse(template).render!(assigns)
        end
      end

      # Ceradoc selects the builder subclass from the flavor root. Extend only
      # the selected instance so builds without a registry use native dispatch.
      module Build
        def parse(source, format: :asciidoc, plugins: nil, **options)
          return super unless %i[asciidoc adoc].include?(format.to_sym)

          require_relative "plugins/asciidoc" if plugins
          return super unless defined?(AsciiDoc)

          # A resolver can start another parse without its outer registry.
          AsciiDoc.with_plugins(plugins) { super }
        end

        def build(document, plugins: nil,
                  root_class: ::Metanorma::Standoc::Document::Root)
          return super(document, root_class: root_class) unless plugins

          instance = builder_class(root_class).new(root_class)
          instance.extend(BlockResolution)
          instance.build_with_plugins(document, plugins)
        end
      end

      module BlockResolution
        def build_with_plugins(document, plugins)
          @plugins = plugins
          build(document)
        end

        private

        # The native ID pass rejects metadata before dispatch. Validate a
        # copy without the plugin's attributes, retaining every authored ID.
        def reserve_ids(node, path)
          return super unless @plugins.resolver_for(node)

          copy = node.dup
          copy.metadata_entries = []
          copy.element_attributes = []
          super(copy, path)
        end

        def block(parent, node, path)
          resolver = @plugins.resolver_for(node)
          return super unless resolver

          context = Context.new(plugins: @plugins, root: @root, parent: parent,
                                path: path, id: id(node, path))
          result = resolver.call(node, context)
          components = result.is_a?(Array) ? result : [result]
          components.each do |component|
            append_component(parent, component, path)
          end
        end

        def append_component(parent, component, path)
          unless component.is_a?(Lutaml::Model::Serialize)
            raise ArgumentError, "Expected a Document component at #{path}"
          end

          tag = component.class.mappings_for(:xml).element_name
          append(parent, tag, component)
        end
      end
    end
  end
end

Ceradoc::Metanorma::Builder.singleton_class.prepend(Metanorma::Document::Plugins::Build)
