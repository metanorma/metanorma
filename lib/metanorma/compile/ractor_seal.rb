# frozen_string_literal: true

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
          # Asciidoctor registries are sealed only when a flavor still
          # loads Asciidoctor; the core and model front end do not.
          if defined?(::Asciidoctor)
            seal_converters!
            seal_asciidoctor_constants!
          end
          seal_other_constants!
          if defined?(::Asciidoctor)
            seal_extension_groups!
            seal_safe_mode!
          end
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
          seal_processor_configs! if defined?(::Asciidoctor)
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
        # conversion (e.g. Metanorma::Gb::VERSION). Seal every loaded
        # flavor module reachable through the registered flavor table's
        # model roots so none of those constants reaches a worker
        # unshareable.
        def seal_flavor_namespaces!
          return unless defined?(::Metanorma::Core::Flavors)

          roots = {}
          ::Metanorma::Core::Flavors.table.each do |flavor|
            klass = flavor.model_root_class
            klass.is_a?(Class) or next
            parts = klass.name.to_s.split("::")
            parts.length >= 2 or next
            mod = begin
              Object.const_get(parts[0, 2].join("::"))
            rescue NameError
              next
            end
            roots[mod] = true
          end
          roots.each_key { |mod| seal_namespace_constants!(mod, tolerant: true) }
        rescue Ractor::Error
          nil
        end
















        public

        def install_prepends!
          if defined?(::Asciidoctor)
            ::Asciidoctor::Converter.singleton_class
              .prepend(ConverterFactorySeal)
            ::Asciidoctor::Extensions.singleton_class.prepend(ExtensionsSeal)
            ::Asciidoctor::Extensions::InlineMacroProcessor
              .prepend(InlineMacroProcessorSeal)
            ::Asciidoctor::LoggerManager.singleton_class
              .prepend(LoggerManagerSeal)
            ::Asciidoctor::SafeMode.singleton_class.prepend(SafeModeSeal)
          end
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
          if defined?(::Asciidoctor)
            ::Asciidoctor::Extensions::Processor
              .singleton_class.prepend(ProcessorConfigSeal)
          end
          install_weakref_seal!
          install_relaton_scraper_seal!
          install_relaton_db_seal!
        end




      end








      # Metanorma::Core::Flavors publishes its own worker snapshot.





    end
  end
end
