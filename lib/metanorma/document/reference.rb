# frozen_string_literal: true

require_relative "reference/cache"

module Metanorma
  module Document
    # Lazy external-reference nodes with a format-specific validation
    # lifecycle: unchecked -> checked (the referenced file exists) ->
    # validated (the media type/extension's validator ran). Validators
    # register by media type or extension; the default registry carries
    # the SVG (Claricle/Eikogram conformance and repair) and structured
    # (Lutaml/YAML/JSON syntax and model schema) validators. Nodes never
    # retain asset bytes; validation results are cached per Ractor by
    # path/stat/validator/options with content stripped.
    module Reference
      autoload :Cache, "#{__dir__}/reference/cache"
      autoload :Node, "#{__dir__}/reference/node"
      autoload :ValidationResult, "#{__dir__}/reference/validation_result"
      autoload :ValidatorRegistry, "#{__dir__}/reference/validator_registry"
      autoload :Validators, "#{__dir__}/reference/validators"

      module_function

      # A fresh registry with the core validators registered.
      def build_default_registry
        ValidatorRegistry.new.tap do |registry|
          registry.register(Validators::Svg.new)
          registry.register(Validators::Structured.new)
        end
      end

      # The current Ractor's default registry; built lazily so a worker
      # Ractor never reads a registry object owned by the main Ractor.
      def default_registry
        store[:metanorma_reference_registry] ||= build_default_registry
      end

      # Resolve, check and validate +target+ in one call, returning the
      # Node (its #diagnostics and #status hold the outcome).
      def validate(target, base_dir: nil, registry: default_registry,
                   cache: default_cache, **options)
        Node.new(target: target, base_dir: base_dir)
          .tap do |node|
          node.validate!(registry: registry, cache: cache,
                         **options)
        end
      end

      def store
        Ractor.current.respond_to?(:[]) ? Ractor.current : Thread.current
      end
    end
  end
end
