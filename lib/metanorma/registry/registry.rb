# Registry of all Metanorma types and entry points

require "metanorma-taste"

class Error < StandardError
end

module Metanorma
  # Central registry for managing Metanorma processors, flavors, and their aliases
  #
  # The registry is scoped to the current Ractor's {Metanorma::Context}:
  # the main Ractor keeps one instance, and a worker builds its own from
  # the processor classes registered in main. A worker never reads the
  # main registry's mutable processor table.
  #
  # Each flavor carries exactly one canonical name; the former
  # legacy-alias table (csd, m3d, mpfd, csand) is deleted — an unknown
  # flavor name resolves to nothing rather than to a canonical flavor.
  #
  # @example Basic usage
  #   registry = Metanorma::Registry.instance
  #
  #   # Register a processor
  #   registry.register(MyProcessor)
  #
  #   # Look up flavor aliases
  #   registry.alias(:icc)  # => :iso
  #
  #   # Register custom aliases
  #   registry.register_alias(:my_flavor, :iso)
  #
  # @example Finding processors
  #   processor = registry.find_processor(:iso)
  #   formats = registry.output_formats
  #   backends = registry.supported_backends
  class Registry
    attr_reader :processors, :tastes

    # The current Ractor's registry. The main Ractor records the processor
    # classes and custom aliases registered on it; a worker rebuilds its
    # own registry from those shareable snapshots.
    def self.instance
      Metanorma::Context.current.fetch(:registry) do
        new.tap do |registry|
          registered_processor_classes.each { |klass| registry.register(klass) }
          registered_alias_map.each do |name, target|
            registry.register_alias(name, target)
          end
        end
      end
    end

    # Processor classes registered in the main Ractor. Workers read this
    # shareable snapshot; an empty registry in a worker is not written back.
    def self.registered_processor_classes
      classes = @registered_processor_classes
      return classes if classes
      return Ractor.make_shareable([]) unless Ractor.current == Ractor.main

      @registered_processor_classes = Ractor.make_shareable([])
    end

    def self.register_processor_class(processor)
      return unless Ractor.current == Ractor.main
      return if registered_processor_classes.include?(processor)

      @registered_processor_classes = Ractor.make_shareable(
        (registered_processor_classes + [processor]).freeze,
      )
    end

    # Custom aliases registered in the main Ractor (register_alias).
    def self.registered_alias_map
      aliases = @registered_alias_map
      return aliases if aliases
      return Ractor.make_shareable({}) unless Ractor.current == Ractor.main

      @registered_alias_map = Ractor.make_shareable({})
    end

    def self.register_processor_alias(alias_name, target_flavor)
      return unless Ractor.current == Ractor.main

      name = alias_name.to_sym
      target = target_flavor.to_sym
      return if registered_alias_map[name] == target

      @registered_alias_map = Ractor.make_shareable(
        registered_alias_map.merge(name => target),
      )
    end

    # Initialize the registry with processors, tastes, and aliases
    #
    # Sets up the registry by:
    # 1. Initializing empty processors hash
    # 2. Connecting to the TasteRegister instance
    # 3. Initializing empty runtime aliases
    def initialize
      @processors = {}
      @tastes = Metanorma::TasteRegister.instance
      @custom_aliases = {}
    end

    # Look up the canonical flavor name for a given alias
    #
    # Checks aliases in priority order:
    # 1. Runtime-registered aliases (processor short names, register_alias)
    # 2. Taste-based aliases from TasteRegister
    # 3. Returns nil if no alias found
    #
    # @param flavour [Symbol, String, nil] The flavor alias to look up
    # @return [Symbol, nil] The canonical flavor name, or nil if no alias exists
    #
    # @example
    #   registry.alias(:icc)  # => :iso (from taste configuration)
    #   registry.alias(:unknown)  # => nil
    #   registry.alias(nil)  # => nil
    def alias(flavour)
      return nil if flavour.nil?

      flavour_sym = flavour.to_sym

      # Check runtime aliases first
      return @custom_aliases[flavour_sym] if @custom_aliases.key?(flavour_sym)

      # Then check taste aliases; a directly installed flavor gem of the
      # same name takes precedence over a legacy taste alias, as in
      # FlavorLoader.taste2flavor.
      taste_aliases = @tastes.aliases
      if taste_aliases.key?(flavour_sym) &&
          defined?(Metanorma::Core::FlavorLoader) &&
          Metanorma::Core::FlavorLoader.gem_installed?(
            Metanorma::Core::FlavorLoader.stdtype2flavor_gem(flavour_sym),
          )
        return flavour_sym
      end

      taste_aliases[flavour_sym]
    end

    # Register a custom alias mapping
    #
    # Allows runtime registration of flavor aliases. Custom aliases take precedence
    # over taste-based aliases, allowing overrides of taste configurations.
    #
    # @param alias_name [Symbol, String] The alias name to register
    # @param target_flavor [Symbol, String] The canonical flavor it should map to
    #
    # @example
    #   registry.register_alias(:my_custom, :iso)
    #   registry.alias(:my_custom)  # => :iso
    #
    #   # Override a taste alias
    #   registry.register_alias(:icc, :custom_iso)
    def register_alias(alias_name, target_flavor)
      @custom_aliases[alias_name.to_sym] = target_flavor.to_sym
      self.class.register_processor_alias(alias_name, target_flavor)
    end

    # Register a Metanorma processor
    #
    # Registers a processor class and automatically creates aliases for all its
    # short names. The last short name is considered the canonical name.
    #
    # @param processor [Class] A processor class that inherits from Metanorma::Processor
    # @raise [Error] If the processor doesn't inherit from Metanorma::Processor
    # @return [Array<Symbol>] Array of short names for the processor
    #
    # @example
    #   registry.register(Metanorma::ISO::Processor)
    #   # Registers processor and creates aliases for all its short names
    def register(processor)
      unless processor < ::Metanorma::Processor
        raise Error, "Processor must inherit from Metanorma::Processor"
      end

      # The last short name is the canonical name
      processor_instance = processor.new
      short_names = Array(processor_instance.short)
      canonical_name = short_names.last

      # Register processor with canonical name
      @processors[canonical_name] = processor_instance

      # Create aliases for all short names pointing to canonical name
      short_names.each { |name| @custom_aliases[name] = canonical_name }
      self.class.register_processor_class(processor)

      Util.log("[metanorma] processor \"#{short_names.first}\" registered", :info)
      short_names
    end

    # Find a registered processor by its short name
    #
    # @param short [Symbol, String] The short name of the processor to find
    # @return [Metanorma::Processor, nil] The processor instance, or nil if not found
    #
    # @example
    #   processor = registry.find_processor(:iso)
    #   processor = registry.find_processor("iso")
    def find_processor(short)
      @processors[short.to_sym]
    end

    # Get list of all supported backend names
    #
    # @return [Array<Symbol>] Array of registered processor backend names
    #
    # @example
    #   registry.supported_backends  # => [:iso, :iec, :itu, ...]
    def supported_backends
      @processors.keys
    end

    # Get output formats supported by each registered processor
    #
    # @return [Hash<Symbol, Hash>] Hash mapping processor names to their output formats
    #
    # @example
    #   registry.output_formats
    #   # => { iso: { html: "html", pdf: "pdf", ... }, iec: { ... }, ... }
    def output_formats
      @processors.inject({}) do |acc, (k, v)|
        acc[k] = v.output_formats
        acc
      end
    end

    # Get XML root tags for processors with backends, resolved through
    # the flavor table's converter factory (no Asciidoctor document).
    #
    # @return [Hash<Symbol, String>] Hash mapping processor names to their XML root tags
    #
    # @example
    #   registry.root_tags
    #   # => { iso: "iso-standard", iec: "iec-standard", ... }
    def root_tags
      @processors.inject({}) do |acc, (k, v)|
        if v.converter_backend
          conv_class = Metanorma::Core::Flavors
            .converter_for(v.converter_backend) or
            raise "No Metanorma converter registered for " \
                  "#{v.converter_backend}"
          acc[k] = conv_class.for_model(v.converter_backend, nil).xml_root_tag
        end
        acc
      end
    end
  end
end
