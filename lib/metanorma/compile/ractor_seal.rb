# frozen_string_literal: true

require "htmlentities"

module Metanorma
  class Compile
    # Prepares the process for compiling documents inside non-main
    # Ractors (fractor workers).
    #
    # A Ractor may not read class variables, globals, or non-shareable
    # constants / module instance variables of classes shared with the
    # main Ractor. Third-party libraries keep state there:
    #
    # * Liquid — the environment/strainer templates and the condition /
    #   drop registries;
    # * Lutaml models and the Relaton render / db scrapers;
    # * Faraday middleware tables, HTMLEntities tables, JapaneseCalendar
    #   constants, and WeakRef's class-variable map;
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

      class << self
        attr_reader :liquid_strainer_class, :liquid_templates_root,
                    :sealed_liquid_condition_operators,
                    :sealed_liquid_condition_literals

        # Snapshot the process-global registries and install the worker
        # overrides. Call once in the main Ractor, after all flavours are
        # loaded.
        def seal!
          return true if @sealed

          ThirdPartySeals
          StdlibSeals
          seal_other_constants!
          seal_model_frontend!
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
          install_prepends!
          @sealed = true
        end

        def sealed?
          @sealed == true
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

        # Constants outside the metanorma modules read from a worker:
        # third-party tables, and the constants owned by the metanorma
        # modules. Each owner publishes its own namespace.
        def seal_other_constants!
          seal_third_party_constants!
          seal_stdlib_constants!
          ::Metanorma::Utils.publish_ractor_state! if defined?(::Metanorma::Utils)
          ::Metanorma::Image.publish_ractor_state! if
            defined?(::Metanorma::Image)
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
          require "metanorma/i18n" unless defined?(::Metanorma::I18n)
          ::Metanorma::I18n.publish_ractor_state!
          if defined?(::Metanorma::Requirements::I18n)
            ::Metanorma::Requirements::I18n.publish_ractor_state!
          end
          ::Metanorma::Presentation.publish_ractor_state! if
            defined?(::Metanorma::Presentation)
          ::Metanorma::Output.publish_ractor_state! if
            defined?(::Metanorma::Output)
          seal_flavor_namespaces!
        end

        # The model front end builds documents inside worker Ractors: its
        # registries and class trees (adapter table, inline-element tables,
        # and the document model namespaces) must be loaded and shareable
        # in main before the worker starts.
        def seal_model_frontend!
          defined?(::Metanorma::Document) or return
          require "metanorma/document/builder"
          require "metanorma/document/components"
          require "metanorma/document/reference"
          roots = [::Metanorma::Document::Builder,
                   ::Metanorma::Document::Components,
                   ::Metanorma::Document::Reference]
          roots << ::Metanorma::Standoc::Document if
            defined?(::Metanorma::Standoc::Document)
          roots << ::Metanorma::Generic::Document if
            defined?(::Metanorma::Generic::Document)
          roots.each do |root|
            seal_namespace_constants!(root, tolerant: true)
          end
        rescue NameError, LoadError
          nil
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
          install_weakref_seal!
          install_relaton_scraper_seal!
          install_relaton_db_seal!
        end




      end








      # Metanorma::Core::Flavors publishes its own worker snapshot.





    end
  end
end
