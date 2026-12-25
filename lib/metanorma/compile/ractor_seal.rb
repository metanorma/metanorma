# frozen_string_literal: true

require "asciidoctor"
require "htmlentities"

module Metanorma
  class Compile
    # Prepares the process for compiling documents inside non-main
    # Ractors (fractor workers).
    #
    # A Ractor may not read class variables, globals, or non-shareable
    # constants / module instance variables of classes shared with the
    # main Ractor. Asciidoctor keeps several of its registries in that
    # state:
    #
    # * Asciidoctor::Converter::DefaultFactory — @@registry, @@catch_all,
    #   @@mutex (converter.rb:291-338), read on every document through
    #   Converter.for (Document#create_converter -> Converter.create);
    # * Asciidoctor::InlineMacroProcessor — @@rx_cache (extensions.rb:628);
    # * Asciidoctor::Extensions — the @groups module ivar holding the
    #   registration Procs (extensions.rb:1480), read for every document
    #   by Registry#activate (document.rb:498), and the @auto_id counter
    #   (extensions.rb:1475) behind every unnamed extension group;
    # * Asciidoctor::Extensions::Processor — the @config class ivar
    #   (extensions.rb:44), read by Processor#initialize for every
    #   extension instance a registry builds;
    # * Asciidoctor::LoggerManager — @logger and the memoize_logger
    #   singleton-class rewrite (logging.rb:94-118);
    # * unfrozen data constants throughout the Asciidoctor namespace
    #   (DEFAULT_ATTRIBUTES, BACKEND_ALIASES, Parser::AuthorKeys, ...);
    # * the Metanorma::Registry / TasteRegister singletons, whose state
    #   mutates during a compile.
    #
    # {.seal!} runs once in the main Ractor after every flavour has
    # loaded. It snapshots those registries into frozen shareable
    # tables, freezes the constants, and prepends lookup overrides that
    # apply only in non-main Ractors — in the main Ractor every override
    # delegates to +super+, so behaviour there is unchanged.
    #
    # Worker Ractors need no setup call: once {.seal!} has run, the
    # installed overrides route themselves through the sealed tables.
    module RactorSeal
      autoload :ThirdPartySeals, "metanorma/compile/ractor_seal/third_party"
      autoload :StdlibSeals, "metanorma/compile/ractor_seal/stdlib"

      SealError = Class.new(RuntimeError)

      # Backend name used to read DefaultFactory's catch-all converter
      # through the public +for+ API instead of reaching into its class
      # variables from main.
      CATCH_ALL_PROBE = "\x00metanorma-ractor-seal-probe"

      # Registration of Asciidoctor extensions and converters is a
      # load-time operation; it writes class variables / module ivars
      # that a worker may not touch.
      WORKER_REGISTRATION_ERROR =
        "Asciidoctor converter/extension registration is a load-time " \
        "operation and cannot run outside the main Ractor"

      class << self
        attr_reader :sealed_converters, :sealed_converter_catch_all,
                    :sealed_extension_groups, :sealed_safe_mode_names,
                    :sealed_processor_classes, :sealed_flavors,
                    :liquid_strainer_class, :liquid_templates_root,
                    :sealed_liquid_condition_operators,
                    :sealed_liquid_condition_literals

        # Snapshot Asciidoctor's global registries and install the
        # worker overrides. Call once in the main Ractor, after all
        # flavours and extensions are loaded.
        def seal!
          return true if @sealed

          ThirdPartySeals
          StdlibSeals
          seal_flavor_renderers!
          seal_converters!
          seal_asciidoctor_constants!
          seal_other_constants!
          seal_extension_groups!
          seal_safe_mode!
          seal_processor_classes!
          seal_flavor_configurations!
          seal_liquid!
          seal_liquid_condition!
          seal_flavor_namespaces!
          seal_liquid_drops!
          ::Metanorma::Core::GemDirs.seal!
          # The Ractor snapshot API and the shareable flavor renderer
          # closures ship together in metanorma-taste; a bundle still on an
          # older taste gem seals without the flavor table/taste register.
          if ::Metanorma::TasteRegister.respond_to?(:publish_ractor_state!)
            seal_flavor_table!
            ::Metanorma::TasteRegister.publish_ractor_state!
          end
          # rhoella (the localization engine) publishes its resolved data
          # directories and seeds its native core for worker Ractors; a
          # bundle still on an older rhoella seals without it.
          if defined?(::Rhoella) && ::Rhoella.respond_to?(:publish_ractor_state!)
            ::Rhoella.publish_ractor_state!
          end
          seal_processor_configs!
          install_prepends!
          @sealed = true
        end

        def sealed?
          @sealed == true
        end

        def converter_for(backend)
          sealed_converters.fetch(backend) { sealed_converter_catch_all }
        end



        private



        private


        def seal_private_constant!(mod, name)
          return unless defined?(mod) && mod.const_defined?(name, false)

          Ractor.make_shareable(mod.const_get(name))
        end

        def seal_namespace_constants!(root, tolerant: false)
          queue = [root]
          seen = {}
          until queue.empty?
            mod = queue.shift
            next if seen[mod]

            seen[mod] = true
            mod.constants(false).each do |name|
              # Resolve autoloads too: an autoloaded submodule's
              # constants (e.g. Metanorma::Html::Concerns::TextExtraction
              # RENDERED_TWIN_SIBLING) would otherwise never be sealed.
              value = constant_value(mod, name) or next
              if value.is_a?(Module)
                queue << value if value.name&.start_with?("#{root.name}::")
              elsif !Ractor.shareable?(value)
                seal_constant_value(mod, name, value, tolerant: tolerant)
              end
            end
          end
        end

        def constant_value(mod, name)
          mod.const_get(name, false)
        rescue NameError, LoadError
          nil
        end

        # A tolerant walk skips constants that cannot be made shareable
        # (e.g. a Mutex constant); a worker accessing such a constant will
        # raise on its own.
        def seal_constant_value(mod, name, value, tolerant: false)
          Ractor.make_shareable(value)
        rescue Ractor::Error => e
          return if tolerant

          raise SealError, "cannot seal constant #{mod.name}::#{name}: " \
                           "#{e.message}"
        end

        # Constants outside the Asciidoctor namespace read from a
        # worker: htmlentities' entity tables, and Metanorma's own
        # message tables (shallow-frozen hashes whose nested values are
        # still unfrozen).
        def seal_other_constants!
          seal_third_party_constants!
          seal_stdlib_constants!
          seal_namespace_constants!(::Metanorma::Utils, tolerant: true) if
            defined?(::Metanorma::Utils)
          seal_namespace_constants!(::Metanorma::Standoc, tolerant: true) if
            defined?(::Metanorma::Standoc)
          seal_flavor_log_messages!
          seal_namespace_constants!(::Metanorma::Compile, tolerant: true)
          seal_namespace_constants!(::Metanorma::Input, tolerant: true) if
            defined?(::Metanorma::Input)
          seal_namespace_constants!(::Metanorma::Processor, tolerant: true) if
            defined?(::Metanorma::Processor)
          seal_namespace_constants!(::Metanorma::Generic) if
            defined?(::Metanorma::Generic)
          seal_namespace_constants!(::Metanorma::Html, tolerant: true) if
            defined?(::Metanorma::Html)
          seal_namespace_constants!(::IsoDoc, tolerant: true) if
            defined?(::IsoDoc)
          if defined?(::Metanorma::Standoc::Converter::STANDOC_LOG_MESSAGES)
            Ractor.make_shareable(
              ::Metanorma::Standoc::Converter::STANDOC_LOG_MESSAGES,
            )
          end
          return unless defined?(::Metanorma::Generic::Converter::GENERIC_LOG_MESSAGES)

          Ractor.make_shareable(
            ::Metanorma::Generic::Converter::GENERIC_LOG_MESSAGES,
          )
        end

        # Flavor gems ship their log-message tables as unfrozen Hash
        # constants (Metanorma::Iso::Converter::ISO_LOG_MESSAGES, ...);
        # workers resolve message ids through them.
        def seal_flavor_log_messages!
          ObjectSpace.each_object(Module) do |mod|
            seal_module_log_messages(mod)
          end
        end

        def seal_module_log_messages(mod)
          name = mod.name
          name&.start_with?("Metanorma::") or return
          mod.constants(false).each do |const_name|
            const_name.to_s.end_with?("_LOG_MESSAGES") or next
            value = mod.const_get(const_name, false)
            next if value.is_a?(Module) || Ractor.shareable?(value)

            Ractor.make_shareable(value)
          rescue Ractor::Error, NameError
            nil
          end
        rescue StandardError, Ractor::Error
          nil
        end
















        public

        # The processor classes registered in the main-process Registry;
        # each worker rebuilds its own Registry from them (see RegistrySeal).
        def seal_processor_classes!
          classes = ::Metanorma::Registry.instance.processors
            .values.map(&:class)
          @sealed_processor_classes = Ractor.make_shareable(classes.freeze)
        end

        # Generic-derived flavors keep their configuration in a module ivar
        # (Metanorma::Bipm.configuration) read when the processor is
        # instantiated (Registry#register); freeze those shareable so a
        # worker can build its own registry without touching mutable
        # module state.
        def seal_flavor_configurations!
          Array(@sealed_processor_classes).each do |klass|
            mod = module_for_name(klass.name)
            next unless mod&.respond_to?(:configuration)

            Ractor.make_shareable(mod.configuration)
          rescue Ractor::IsolationError
            nil
          end
        end

        def module_for_name(name)
          parent = name.to_s.rpartition("::").first
          parent.empty? ? nil : Object.const_get(parent)
        rescue NameError
          nil
        end

        # Metanorma.versioned walks every constant in the Metanorma
        # namespace via all_modules (const_get on each, triggering
        # autoloads) — a worker may not read most of those constants.
        # Resolve the flavour module directly instead (see Converter#version).
        # Flavor gems keep lookup tables, stage abbreviations and message
        # maps in constants (Metanorma::Gb::Converter::STAGE_ABBRS_CN, ...);
        # make the namespace constants of every loaded flavor module
        # shareable for workers.
        def seal_flavor_namespaces!
          roots = gem_namespace_roots
          seen = {}
          ::Metanorma.all_modules(::Metanorma).each do |mod|
            next if seen[mod]

            seen[mod] = true
            seal_namespace_constants!(mod, tolerant: true)
          rescue StandardError, Ractor::Error
            nil
          end
          Object.constants(false).each do |name|
            value = begin
              Object.const_get(name, false)
            rescue StandardError, LoadError
              nil
            end
            next unless value.is_a?(Module)
            next unless gem_namespace?(name, roots)

            seal_namespace_constants!(value, tolerant: true)
          rescue StandardError, Ractor::Error
            nil
          end
        end

        FLAVOR_NAMESPACE_GEM_PREFIXES = %w[
          metanorma isodoc relaton pubid lutaml rhoella leptris gb-
          unitsml html2doc plurimath emf2svg vectory mnconvert xmi canon
          fontist mn2pdf tokenizer
        ].freeze

        def gem_namespace_roots
          ::Gem.loaded_specs.values.filter_map do |spec|
            next if spec.respond_to?(:default_gem?) && spec.default_gem?
            next if spec.respond_to?(:bundled_gem?) && spec.bundled_gem?
            next unless FLAVOR_NAMESPACE_GEM_PREFIXES.any? { |p| spec.name.start_with?(p) }

            spec.full_gem_path
          end
        end

        def gem_namespace?(name, roots)
          path = Object.const_source_location(name)&.first
          return false unless path

          roots.any? { |root| path.start_with?("#{root}/") }
        end




        # Flavor gems register html renderer resolvers as top-level lambdas
        # (their self is the main object, so they are not shareable): each
        # requires the flavor's html module and returns its Renderer class.
        # Resolve every resolver up front — before the seals that freeze the
        # registries those modules write (theme dirs, renderer registries) —
        # so sealing the flavor table later sees loaded modules and modules
        # loaded later do not mutate a sealed registry.
        def seal_flavor_renderers!
          return unless defined?(::Metanorma::Core::Flavors)

          ::Metanorma::Core::Flavors.table.to_a.each do |flavor|
            flavor.renderers.each_value do |entry|
              next unless entry.is_a?(Proc)

              entry.call(nil)
            rescue StandardError
              nil
            end
          end
        end

        # The flavor/taste table (Metanorma::Core::Flavors) is memoised in a
        # module ivar and holds Flavor entries with renderer Procs. Seal
        # each entry as a shareable descriptor; a worker builds its own
        # FlavorRegistry from them (see FlavorsSeal).
        def seal_flavor_table!
          descriptors = ::Metanorma::Core::Flavors.table.to_a.map do |flavor|
            flavor_descriptor(flavor)
          rescue Ractor::IsolationError => e
            raise SealError,
                  "cannot seal flavor #{flavor.name.inspect}: #{e.message}"
          end
          @sealed_flavors = Ractor.make_shareable(descriptors.freeze)
        end

        # Worker-side reconstruction of the flavor table registry.
        def build_flavor_table
          registry = ::Metanorma::Core::FlavorRegistry.new
          sealed_flavors.each do |attrs|
            registry.register(::Metanorma::Core::Flavor.new(**attrs))
          end
          registry
        end

        # Worker-side reconstruction of the flavour Registry singleton: it
        # carries mutable per-process state (memoised processors), so a
        # worker builds its own instance from the sealed processor classes
        # instead of reading the frozen-in-main singleton class variables.
        # (TasteRegister builds its worker instance from the snapshot
        # published by its own publish_ractor_state!.)
        def build_registry
          # Singleton makes new/allocate private; instance_eval calls them
          # without a receiver, without touching @singleton__instance__.
          registry = ::Metanorma::Registry.instance_eval { new }
          sealed_processor_classes.each { |klass| registry.register(klass) }
          registry
        end

        private

        def flavor_descriptor(flavor)
          {
            name: flavor.name,
            base_flavor: flavor.base_flavor,
            gem: flavor.gem,
            model_root: flavor.model_root,
            processor: flavor.processor,
            renderers: shareable_renderers(flavor),
            pubid_module: flavor.pubid_module,
            branding_dir: flavor.branding_dir,
            publisher_abbr: flavor.publisher_abbr,
            doctype_map: Ractor.make_shareable(flavor.doctype_map),
            semantic_input: flavor.semantic_input,
            html_engine: flavor.html_engine,
          }
        end

        # Flavor gems register html renderer resolvers as top-level lambdas
        # whose self is the main object, so they cannot be made shareable.
        # They are loader procs (require the flavor's html module and return
        # its Renderer class); resolve them once here in the main Ractor.
        def shareable_renderers(flavor)
          Ractor.make_shareable(flavor.renderers)
        rescue Ractor::IsolationError
          resolvers = flavor.renderers.transform_values do |entry|
            resolver = entry.is_a?(Proc) ? entry.call(nil) : entry
            resolver.is_a?(Class) or
              raise SealError,
                    "cannot seal flavor #{flavor.name.inspect}: renderer " \
                    "resolver does not resolve to a class"
            resolver
          end
          Ractor.make_shareable(resolvers)
        end

        def install_prepends!
          ::Asciidoctor::Converter.singleton_class.prepend(ConverterFactorySeal)
          ::Asciidoctor::Extensions.singleton_class.prepend(ExtensionsSeal)
          ::Asciidoctor::Extensions::InlineMacroProcessor.prepend(InlineMacroProcessorSeal)
          ::Asciidoctor::LoggerManager.singleton_class.prepend(LoggerManagerSeal)
          ::Asciidoctor::SafeMode.singleton_class.prepend(SafeModeSeal)
          ::String.prepend(StringUnicodeNormalizeSeal)
          if defined?(::Liquid::Environment)
            ::Liquid::Environment.prepend(LiquidEnvironmentSeal)
            ::Liquid::Environment.singleton_class.prepend(LiquidEnvironmentSeal)
          end
          if defined?(::Liquid::Condition)
            ::Liquid::Condition.singleton_class.prepend(LiquidConditionSeal)
          end
          if defined?(::Liquid::Drop)
            ::Liquid::Drop.singleton_class.prepend(LiquidDropSeal)
          end
          ::Asciidoctor::Extensions::Processor
            .singleton_class.prepend(ProcessorConfigSeal)
          install_weakref_seal!
          install_relaton_scraper_seal!
          install_relaton_db_seal!
          ::Metanorma::Registry.singleton_class.prepend(RegistrySeal)
          if @sealed_flavors
            ::Metanorma::Core::Flavors.singleton_class.prepend(FlavorsSeal)
          end
        end




      end








      # The flavor registry is a Singleton whose instance holds mutable
      # state; a worker gets its own instance rebuilt from the sealed
      # processor classes.
      module RegistrySeal
        def instance
          return super if Ractor.current == Ractor.main

          ::Metanorma::Context.current.fetch(:metanorma_ractor_registry) do
            Metanorma::Compile::RactorSeal.build_registry
          end
        end
      end




      # Metanorma::Core::Flavors.table memoises a FlavorRegistry in the
      # module ivar @table; a worker builds its own registry from the
      # sealed Flavor descriptors.
      module FlavorsSeal
        def table
          return super if Ractor.current == Ractor.main

          ::Metanorma::Context.current.fetch(:metanorma_ractor_flavor_table) do
            Metanorma::Compile::RactorSeal.build_flavor_table
          end
        end
      end





    end
  end
end
