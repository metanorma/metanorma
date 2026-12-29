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
    # Only the constants already loaded in every flavor namespace are
    # sealed by {.seal!}; the namespaces of the flavors a worker pool
    # will compile are resolved (autoloads included) by {.seal_flavors!}
    # (or the +flavors:+ argument of {.seal!}).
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
                    :liquid_strainer_class, :liquid_templates_root,
                    :sealed_liquid_condition_operators,
                    :sealed_liquid_condition_literals

        # Snapshot Asciidoctor's global registries and install the
        # worker overrides. Call once in the main Ractor, after all
        # flavours and extensions are loaded. +flavors+ names the
        # flavors the worker pool will compile (flavor/taste names or
        # their top-level modules); those namespaces are resolved for
        # workers (see {.seal_flavors!}), while unrelated flavor
        # namespaces keep their autoloads untouched.
        def seal!(flavors: nil)
          return seal_flavors!(flavors) if @sealed

          ThirdPartySeals
          StdlibSeals
          seal_converters!
          seal_asciidoctor_constants!
          seal_other_constants!
          seal_extension_groups!
          seal_safe_mode!
          seal_liquid!
          seal_liquid_condition!
          seal_liquid_drops!
          seal_lutaml_models!
          ::Metanorma::Core::GemDirs.seal!
          # The flavor table and taste register publish their own
          # shareable snapshots; a bundle still on an older taste gem
          # seals without the taste register.
          ::Metanorma::Core::Flavors.publish_ractor_state!
          if ::Metanorma::TasteRegister.respond_to?(:publish_ractor_state!)
            ::Metanorma::TasteRegister.publish_ractor_state!
          end
          # rhoella (the localization engine) publishes its resolved data
          # directories and seeds its native core for worker Ractors; a
          # bundle still on an older rhoella seals without it.
          if defined?(::Rhoella) && ::Rhoella.respond_to?(:publish_ractor_state!)
            ::Rhoella.publish_ractor_state!
          end
          seal_plugin_autoloads!
          seal_processor_configs!
          install_prepends!
          @sealed = true
          seal_flavors!(flavors) if flavors
          true
        end

        def sealed?
          @sealed == true
        end

        def converter_for(backend)
          sealed_converters.fetch(backend) { sealed_converter_catch_all }
        end

        # Resolve and seal the namespaces of the flavors the worker pool
        # will compile: +flavors+ takes flavor/taste names or their
        # top-level modules. Call in the main Ractor, before spawning
        # (or re-spawning) a worker for that flavor; safe to call
        # repeatedly, and after {.seal!}. Only the named flavors'
        # autoloads are resolved — an unrelated installed flavor is
        # never walked.
        def seal_flavors!(*flavors)
          flavors = flavors.flatten.compact
          return true if flavors.empty?
          return true unless defined?(::Metanorma::Core::Flavors)

          @sealed_flavor_roots ||= {}
          seal_active_flavor_roots(flavors)
          seal_processor_configs! if @sealed
          true
        rescue Ractor::Error
          true
        end

        private



        private


        def seal_private_constant!(mod, name)
          return unless defined?(mod) && mod.const_defined?(name, false)

          Ractor.make_shareable(mod.const_get(name))
        end

        def seal_namespace_constants!(root, tolerant: false,
                                      resolve_autoloads: true)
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
              # A flavor namespace that is not being compiled skips them,
              # so sealing never walks an unrelated flavor's load path.
              next if !resolve_autoloads && mod.autoload?(name, false)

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
        # worker: third-party tables, and the constants owned by the
        # metanorma modules. Each owner publishes its own namespace.
        def seal_other_constants!
          seal_third_party_constants!
          seal_stdlib_constants!
          ::Metanorma::Utils.publish_ractor_state! if defined?(::Metanorma::Utils)
          ::Metanorma::Standoc.publish_ractor_state! if
            defined?(::Metanorma::Standoc)
          ::Metanorma::Compile.publish_ractor_state!
          ::Metanorma::Input.publish_ractor_state! if
            defined?(::Metanorma::Input)
          ::Metanorma::Processor.publish_ractor_state!
          ::Metanorma::Generic.publish_ractor_state! if
            defined?(::Metanorma::Generic)
          ::Metanorma::Html.publish_ractor_state! if
            defined?(::Metanorma::Html)
          ::IsoDoc.publish_ractor_state! if defined?(::IsoDoc)
          seal_flavor_namespaces!
        end

        # A flavor gem keeps read-only tables and VERSION strings in its
        # own Metanorma::<Flavor> namespace, read by workers during
        # conversion (e.g. Metanorma::Gb::VERSION). Seal the constants
        # already loaded in every flavor namespace without touching
        # autoloads; the namespaces of the flavors a worker pool compiles
        # are resolved by {.seal_flavors!}. An installed flavor that is
        # not compiled never pays for its lazy load path.
        def seal_flavor_namespaces!
          return unless defined?(::Metanorma::Core::Flavors)

          flavor_table_namespace_names.each do |name|
            mod = lookup_namespace_module(name, resolve_autoloads: false)
            mod and seal_namespace_constants!(mod, tolerant: true,
                                                   resolve_autoloads: false)
          end
        rescue Ractor::Error
          nil
        end

        def seal_active_flavor_roots(flavors)
          active_flavor_namespace_modules(flavors).each do |mod|
            next if @sealed_flavor_roots[mod.name]

            seal_namespace_constants!(mod, tolerant: true,
                                           resolve_autoloads: true)
            @sealed_flavor_roots[mod.name] = true
          end
        end

        def flavor_table_namespace_names
          ::Metanorma::Core::Flavors.table
            .filter_map do |flavor|
              model_root_namespace(model_root_name(flavor.model_root))
            end.uniq
        end

        def model_root_namespace(root_name)
          parts = root_name.split("::")
          return nil if parts.length < 2 || parts[0] != "Metanorma"

          parts[0, 2].join("::")
        end

        def model_root_name(model_root)
          model_root.is_a?(Module) ? model_root.name.to_s : model_root.to_s
        end

        def active_flavor_namespace_modules(flavors)
          Array(flavors).flatten.flat_map do |flavor|
            flavor_namespace_names(flavor).filter_map do |name|
              lookup_namespace_module(name, resolve_autoloads: true)
            end
          end.uniq
        end

        # The namespaces a flavor's constants live under: its
        # Metanorma::<Flavor> module and, when loaded, the
        # IsoDoc::<Flavor> module its renderers use.
        def flavor_namespace_names(flavor)
          parts = flavor_root_name(flavor).split("::")
          return [] unless parts.length >= 2 && parts[0] == "Metanorma"

          names = [parts[0, 2].join("::")]
          if Object.const_defined?(:IsoDoc, false)
            names << "IsoDoc::#{parts[1]}"
          end
          names
        end

        def flavor_root_name(flavor)
          return flavor.name.to_s if flavor.is_a?(Module)

          entry = flavor_table_entry(flavor)
          model_root_name(entry&.model_root)
        end

        def flavor_table_entry(flavor)
          table = ::Metanorma::Core::Flavors.table
          name = flavor.to_sym
          table.canonical(name) || table.find_by_name(name)
        end

        # Resolve a constant path without loading unrelated autoloads;
        # with +resolve_autoloads: false+ a pending autoload counts as
        # not loaded.
        def lookup_namespace_module(name, resolve_autoloads: false)
          current = Object
          name.split("::").each do |part|
            return nil unless current.const_defined?(part, false)
            return nil if !resolve_autoloads && current.autoload?(part, false)

            current = current.const_get(part, false)
          end
          current
        rescue NameError, LoadError
          nil
        end
















        public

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
          begin
            require "fontist/ractor_support"
          rescue LoadError
            nil
          end
          # Fontist's worker TransformationBuilder bypasses Lutaml's
          # TransformationRegistry to avoid its old mutable singleton. The
          # registry is per-Ractor now, and bypassing it also bypasses its
          # cycle detection: a self-referential model recursion overflows
          # the stack. Keep the registry path in workers.
          if defined?(::Lutaml::Model::Serialize::TransformationBuilder) &&
              ::Lutaml::Model::Serialize::TransformationBuilder
                .method_defined?(:__fontist_original_transformation_for)
            ::Lutaml::Model::Serialize::TransformationBuilder.class_eval do
              def transformation_for(format, register = nil, mapping: nil)
                __fontist_original_transformation_for(format, register,
                                                      mapping: mapping)
              end
            end
          end
          ::Asciidoctor::Extensions::Processor
            .singleton_class.prepend(ProcessorConfigSeal)
          install_weakref_seal!
          install_relaton_scraper_seal!
          install_relaton_db_seal!
        end




      end








      # Metanorma::Core::Flavors publishes its own worker snapshot.





    end
  end
end
