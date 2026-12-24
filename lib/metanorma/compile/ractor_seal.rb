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
    #   by Registry#activate (document.rb:498);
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
        attr_reader :sealed_gem_dirs, :sealed_gem_specs
        attr_reader :sealed_converters, :sealed_converter_catch_all,
                    :sealed_extension_groups, :sealed_safe_mode_names,
                    :sealed_processor_classes, :sealed_flavors,
                    :liquid_strainer_class, :liquid_templates_root,
                    :sealed_versioned_modules,
                    :sealed_liquid_condition_operators,
                    :sealed_liquid_condition_literals

        # Snapshot Asciidoctor's global registries and install the
        # worker overrides. Call once in the main Ractor, after all
        # flavours and extensions are loaded.
        def seal!
          return true if @sealed

          require "unicode_normalize/normalize"
          seal_flavor_renderers!
          seal_converters!
          seal_asciidoctor_constants!
          seal_other_constants!
          seal_html_renderer_registries!
          seal_html_theme_dirs!
          seal_extension_groups!
          seal_safe_mode!
          seal_processor_classes!
          seal_flavor_configurations!
          seal_liquid!
          seal_liquid_condition!
          seal_i18n_labels!
          seal_lutaml_models!
          seal_mirror!
          seal_versioned_modules!
          seal_flavor_namespaces!
          seal_liquid_drops!
          ::Metanorma::Core::GemDirs.seal!
          seal_gem_specifications!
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

        # String#unicode_normalize for a worker Ractor: Ruby's stdlib
        # implementation leans on UnicodeNormalize's mutable regexps and memo
        # hashes, which a worker may not read. Normalize through the module's
        # frozen tables instead (block-form gsub); the compiled regexps
        # memoize per Ractor.
        def worker_unicode_normalize(string, form = :nfc)
          encoding = string.encoding
          return worker_normalize_utf8(string, form) if encoding == ::Encoding::UTF_8
          return string if encoding == ::Encoding::US_ASCII

          worker_normalize_utf8(string.encode(::Encoding::UTF_8), form)
            .encode(encoding)
        end

        # A fresh Liquid Environment for a worker Ractor, with the same
        # template file system the main Ractor configured at load.
        def build_liquid_environment
          env = ::Liquid::Environment.new
          if liquid_templates_root
            env.file_system = ::Liquid::LocalFileSystem.new(
              liquid_templates_root, "_%s.html.liquid",
            )
          end
          env
        end

        private

        def worker_normalize_utf8(string, form)
          case form
          when :nfc
            string.gsub(worker_normalize_regexp(:c)) { |m| ::UnicodeNormalize.nfc_one(m) }
          when :nfd
            string.gsub(worker_normalize_regexp(:d)) { |m| ::UnicodeNormalize.nfd_one(m) }
          when :nfkc
            string.gsub(worker_normalize_regexp(:k), ::UnicodeNormalize::KOMPATIBLE_TABLE)
                  .gsub(worker_normalize_regexp(:c)) { |m| ::UnicodeNormalize.nfc_one(m) }
          when :nfkd
            string.gsub(worker_normalize_regexp(:k), ::UnicodeNormalize::KOMPATIBLE_TABLE)
                  .gsub(worker_normalize_regexp(:d)) { |m| ::UnicodeNormalize.nfd_one(m) }
          else
            raise ArgumentError, "Invalid normalization form #{form}."
          end
        end

        def worker_normalize_regexp(kind)
          regexps = ::Metanorma::Context.current
            .fetch(:metanorma_unicode_normalize_regexps) do
              {
                d: Regexp.compile(::UnicodeNormalize::REGEXP_D_STRING, ::Regexp::EXTENDED),
                c: Regexp.compile(::UnicodeNormalize::REGEXP_C_STRING, ::Regexp::EXTENDED),
                k: Regexp.compile(::UnicodeNormalize::REGEXP_K_STRING, ::Regexp::EXTENDED),
              }
            end
          regexps.fetch(kind)
        end

        private

        # Asciidoctor keeps dozens of unfrozen hashes/arrays/sets/
        # strings/procs as constants (DEFAULT_ATTRIBUTES, BACKEND_ALIASES,
        # DELIMITED_BLOCKS, Parser::AuthorKeys, ...), and a worker Ractor
        # may only read shareable constants. Freeze every non-shareable
        # data constant in the Asciidoctor namespace tree.
        def seal_asciidoctor_constants!
          seal_namespace_constants!(::Asciidoctor)
          # ROMAN_NUMERALS is a private constant read by Helpers.int_to_roman.
          seal_private_constant!(::Asciidoctor::Helpers, :ROMAN_NUMERALS)
        end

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
          seal_namespace_constants!(::HTMLEntities)
          seal_html_entities!
          seal_namespace_constants!(::Metanorma::Utils, tolerant: true) if
            defined?(::Metanorma::Utils)
          seal_namespace_constants!(::Metanorma::Standoc, tolerant: true) if
            defined?(::Metanorma::Standoc)
          seal_namespace_constants!(::UUIDTools, tolerant: true) if
            defined?(::UUIDTools)
          require "japanese_calendar"
          seal_japanese_calendar!
          seal_flavor_log_messages!
          seal_faraday!
          seal_namespace_constants!(::Liquid, tolerant: true) if
            defined?(::Liquid)
          seal_namespace_constants!(::Metanorma::Compile, tolerant: true)
          seal_namespace_constants!(::Metanorma::Input, tolerant: true) if
            defined?(::Metanorma::Input)
          seal_namespace_constants!(::Metanorma::Processor, tolerant: true) if
            defined?(::Metanorma::Processor)
          seal_namespace_constants!(::Relaton::Render, tolerant: true) if
            defined?(::Relaton::Render)
          seal_namespace_constants!(::Metanorma::Generic) if
            defined?(::Metanorma::Generic)
          seal_namespace_constants!(::Metanorma::Html, tolerant: true) if
            defined?(::Metanorma::Html)
          seal_namespace_constants!(::IsoDoc, tolerant: true) if
            defined?(::IsoDoc)
          if defined?(::Gem::Requirement::DefaultRequirement)
            # Gem::Requirement matches versions against this unfrozen
            # [operator, version] pair in workers.
            Ractor.make_shareable(::Gem::Requirement::DefaultRequirement)
          end
          if defined?(::Logger::Severity)
            # Logger::Severity::LEVELS is a private, unfrozen Hash constant
            # read by Logger::Severity.coerce in workers.
            Ractor.make_shareable(::Logger::Severity.const_get(:LEVELS))
          end
          begin
            require "tokenizer"
          rescue LoadError
            nil
          end
          if defined?(::Tokenizer::WhitespaceTokenizer)
            # FS is a private Regexp constant read by Tokenizer#tokenize.
            Ractor.make_shareable(
              ::Tokenizer::WhitespaceTokenizer.const_get(:FS),
            )
          end
          if defined?(::UnicodeNormalize)
            # The stdlib regexp source strings are interpolated literals
            # (unfrozen); a worker normalizes through them (see
            # worker_unicode_normalize).
            %i[REGEXP_D_STRING REGEXP_C_STRING REGEXP_K_STRING].each do |name|
              Ractor.make_shareable(::UnicodeNormalize.const_get(name))
            end
          end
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

        # Faraday memoizes defaults and middleware tables in class/module
        # ivars on first use; a worker can neither set nor read unshareable
        # ones. Prime the defaults in main and freeze the registries.
        def seal_faraday!
          require "faraday"
          return unless defined?(::Faraday)

          if defined?(::Faraday::RackBuilder::NO_ARGUMENT)
            Ractor.make_shareable(::Faraday::RackBuilder::NO_ARGUMENT)
          end
          if defined?(::Faraday::Connection::METHODS)
            Ractor.make_shareable(::Faraday::Connection::METHODS)
          end
          ::Faraday.new(url: "http://localhost/") do |f|
            f.options.open_timeout = 1
          end
          seal_faraday_module_state!
          seal_faraday_options_classes!
          seal_faraday_registries!
          seal_faraday_utils!
          seal_namespace_constants!(::Faraday, tolerant: true)
          install_faraday_registry_seal!
        rescue LoadError, StandardError, Ractor::Error
          nil
        end

        def install_faraday_registry_seal!
          seal_faraday_headers_key_map!
          [::Faraday::Middleware, ::Faraday::Adapter,
           ::Faraday::Request, ::Faraday::Response].each do |mod|
            mod.singleton_class.prepend(FaradayRegistrySeal)
          end
          ::Faraday::RackBuilder::Handler.prepend(FaradayHandlerSeal)
          ::Faraday::Utils.singleton_class.prepend(FaradayUtilsSeal)
        end

        # Faraday::Utils::Headers::KeyMap is a Hash whose default proc closes
        # over a Mutex and mutates the hash; a worker cannot read it. A
        # stateless frozen map computes the same names.
        def seal_faraday_headers_key_map!
          headers = ::Faraday::Utils::Headers
          return unless headers.const_defined?(:KeyMap, false)

          headers.module_eval { remove_const(:KeyMap) }
          headers.const_set(:KeyMap, FaradayHeaderKeyMap.new.freeze)
        end

        def seal_faraday_module_state!
          ::Faraday.instance_variables.each do |ivar|
            value = ::Faraday.instance_variable_get(ivar)
            next if value.nil? || Ractor.shareable?(value)

            Ractor.make_shareable(value)
          rescue StandardError, Ractor::Error
            nil
          end
        end

        def seal_faraday_options_classes!
          ObjectSpace.each_object(Class) do |klass|
            next unless klass < ::Faraday::BaseOptions

            klass.member_ivars
            klass.member_writers
          end
          ObjectSpace.each_object(Class) do |klass|
            next unless klass < ::Faraday::Middleware
            next unless klass.respond_to?(:default_options)

            value = klass.default_options
            Ractor.make_shareable(value) unless Ractor.shareable?(value)
          rescue StandardError, Ractor::Error
            nil
          end
        end

        def seal_faraday_registries!
          [::Faraday::Middleware, ::Faraday::Adapter].each do |mod|
            next unless mod.respond_to?(:registered_middleware)

            registry = mod.registered_middleware
            registry.each_key do |key|
              mod.lookup_middleware(key)
            rescue StandardError, Ractor::Error
              nil
            end
            mod.instance_variable_set(
              :@__ractor_registered_middleware__,
              Ractor.make_shareable(registry.dup),
            )
          rescue StandardError, Ractor::Error
            nil
          end
        end

        def seal_faraday_utils!
          ::Faraday::Utils.default_space_encoding
          ::Faraday::Utils.default_params_encoder
          Ractor.make_shareable(::Faraday::Utils.default_space_encoding)
        rescue StandardError, Ractor::Error
          nil
        end

        # JapaneseCalendar holds its era tables and date thresholds as
        # private constants (Era::PERIODS, Calculations::MEIJI_6); private
        # constants are invisible to constants(false), so make them
        # shareable explicitly here (a worker's date formatting reads them).
        def seal_japanese_calendar!
          return unless defined?(::JapaneseCalendar)

          seal_namespace_constants!(::JapaneseCalendar, tolerant: true)
          japanese_calendar_private_constants.each do |mod, name|
            value = mod.module_eval(name)
            Ractor.make_shareable(value) unless value.is_a?(Module)
          rescue NameError, Ractor::Error
            nil
          end
        end

        def japanese_calendar_private_constants
          era = ::JapaneseCalendar::Era
          weekday = ::JapaneseCalendar::Weekday
          deprecation = ::JapaneseCalendar::Deprecation
          [[era, "Period"], [era, "PERIODS"],
           [era::Calculations, "MEIJI_6"], [weekday, "NAMES"],
           [deprecation, "ERA_DIRECTIVES"], [deprecation, "ERA_PATTERN"],
           [deprecation, "WEEKDAY_DIRECTIVES"],
           [deprecation, "WEEKDAY_PATTERN"]]
        rescue NameError
          []
        end

        # Metanorma::Utils::HTML_ENTITIES is a shared HTMLEntities instance
        # whose #decode memoises a Decoder on first use: warm the memo and
        # freeze the instance in main, so a worker reads the shareable
        # constant and decode does not write the frozen ivar.
        def seal_html_entities!
          return unless defined?(::Metanorma::Utils::HTML_ENTITIES)

          entities = ::Metanorma::Utils::HTML_ENTITIES
          entities.decode("&amp;")
          Ractor.make_shareable(entities)
        end

        # Metanorma::Html::BaseRenderer's subclasses memoise their dispatch
        # tables in class ivars (@render_registry / @inline_registry),
        # filled by the register_render calls in their class bodies. Freeze
        # them shareable so a worker's resolve_dispatch can read them.
        def seal_html_renderer_registries!
          return unless defined?(::Metanorma::Html)
          return unless defined?(::Metanorma::Html::BaseRenderer)

          queue = [::Metanorma::Html::BaseRenderer]
          if ::Metanorma::Html.autoload?(:StandardRenderer) ||
              defined?(::Metanorma::Html::StandardRenderer)
            queue << ::Metanorma::Html::StandardRenderer
          end
          seen = {}
          until queue.empty?
            klass = queue.shift
            next if seen[klass]

            seen[klass] = true
            queue.concat(klass.subclasses)
            Ractor.make_shareable(klass.render_registry)
            Ractor.make_shareable(klass.inline_registry)
          end
        end

        # Metanorma::Html::Theme keeps the registered theme directories in
        # class ivars (@extra_themes_dirs / @single_theme_dirs); freeze them
        # shareable so a worker's theme lookup can read them.
        def seal_html_theme_dirs!
          return unless defined?(::Metanorma::Html::Theme)

          Ractor.make_shareable(::Metanorma::Html::Theme.extra_themes_dirs)
          Ractor.make_shareable(::Metanorma::Html::Theme.single_theme_dirs)
          %i[THEMES_DIR TEMPLATES_ROOT LOGO_DIR].each do |name|
            Ractor.make_shareable(::Metanorma::Html::Theme.const_get(name))
          end
        end

        # Asciidoctor::Extensions::Processor.config memoises @config ||= {}
        # per processor class (extensions.rb:44), and Processor#initialize
        # reads it on every document. Pre-initialise and freeze every
        # processor class's config in main so a worker never assigns the
        # class ivar nor reads an unshareable one.
        def seal_processor_configs!
          queue = [::Asciidoctor::Extensions::Processor]
          until queue.empty?
            klass = queue.shift
            queue.concat(klass.subclasses)
            Ractor.make_shareable(klass.config)
          end
        end

        def seal_converters!
          table = {}
          # PROVIDED converters are registered by a lazy require inside
          # DefaultFactory#for, so force them into the snapshot first.
          ::Asciidoctor::Converter::DefaultFactory::PROVIDED.each_key do |name|
            table[name] = ::Asciidoctor::Converter.for(name)
          end
          ::Asciidoctor::Converter.converters.each do |name, converter|
            table[name] = converter
          end
          ::Asciidoctor::BACKEND_ALIASES.each do |name, target|
            table[name] = table[target] if table.key?(target)
          end
          @sealed_converter_catch_all =
            ::Asciidoctor::Converter.for(CATCH_ALL_PROBE)
          @sealed_converters = Ractor.make_shareable(table.freeze)
        end

        def seal_extension_groups!
          table = {}
          ::Asciidoctor::Extensions.groups.each do |name, group|
            table[name] = seal_extension_group(name, group)
          end
          @sealed_extension_groups = Ractor.make_shareable(table.freeze)
        end

        def seal_extension_group(name, group)
          return group unless group.is_a?(Proc)

          Ractor.make_shareable(group)
        rescue Ractor::IsolationError => e
          raise SealError, "extension group #{name.inspect} cannot be shared " \
                           "between Ractors (#{e.message}); define the " \
                           "Asciidoctor::Extensions.register block in a " \
                           "class/module body so its self is shareable"
        end

        def seal_safe_mode!
          names = {}
          ::Asciidoctor::SafeMode.constants(false).each do |const|
            names[::Asciidoctor::SafeMode.const_get(const, false)] =
              const.to_s.downcase
          end
          @sealed_safe_mode_names = Ractor.make_shareable(names.freeze)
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
        # Resolve the flavour -> module map in main and serve it in workers.
        # RubyGems 4 keeps the specification index in class ivars on
        # Gem::Specification that a worker cannot read; flavor code in a
        # worker asks for Gem::Specification.find_by_name(name).gem_dir.
        # Snapshot the loaded specs' gem directories in main.
        def seal_gem_specifications!
          table = {}
          specs = {}
          ::Gem.loaded_specs.each do |name, spec|
            table[name] = spec.gem_dir
            specs[name] = SealedGemSpec.new(name, spec.gem_dir)
          end
          @sealed_gem_dirs = Ractor.make_shareable(table.freeze)
          @sealed_gem_specs = Ractor.make_shareable(specs.freeze)
        end

        def seal_versioned_modules!
          table = {}
          ::Metanorma.all_modules(::Metanorma).each do |mod|
            next unless defined?(mod::VERSION)

            version = mod.const_get(:VERSION)
            Ractor.make_shareable(version) unless version.is_a?(Module)
            table[mod.name.sub(/\AMetanorma::/, "")] = mod
          end
          @sealed_versioned_modules = Ractor.make_shareable(table.freeze)
        end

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

        # Metanorma::Mirror keeps its load-time registries (class tables,
        # the default hooks, the lazily built default registry) in module
        # ivars; freeze them shareable so a worker reads them.
        def seal_mirror!
          return unless defined?(::Metanorma::Mirror)

          registries = [
            ::Metanorma::Mirror.default_hooks,
            ::Metanorma::Mirror.mark_builders,
            ::Metanorma::Mirror.rich_html_renderers,
            ::Metanorma::Mirror.inline_text_substitutions,
            ::Metanorma::Mirror.simple_inline_elements,
            ::Metanorma::Mirror.semx_elements,
            ::Metanorma::Mirror.default_registry,
            ::Metanorma::Mirror.inline_content_iterator,
          ].compact
          registries.each do |registry|
            Ractor.make_shareable(registry)
          rescue Ractor::IsolationError => e
            raise SealError, "cannot seal Metanorma::Mirror: #{e.message}"
          rescue Ractor::Error
            # Ruby 3.4 cannot make a Method object shareable (the mirror
            # registries hold handler Methods); worker mirror support is
            # Ruby-4-only, as before.
            nil
          end
        end

        # Liquid's Environment/StrainerTemplate build paths write class
        # ivars (the inherited hook), which only the main Ractor may do:
        # pre-build the worker strainer template class here, with every
        # filter a worker registers already included (register_filter's
        # add_filter early-returns on an included filter). filter_methods
        # is pinned to a shareable frozen Set — the inherited hook's class
        # ivar would not be readable from a worker.
        def seal_liquid!
          return unless defined?(::Liquid::Environment)

          # The isodoc i18n filters are registered on the environment at
          # I18n construction time (in a worker too): load the module now
          # so it is already included, making that registration a no-op.
          require "isodoc/i18n"
          klass = Class.new(::Liquid::StrainerTemplate)
          filters = [::Liquid::StandardFilters]
          filters << ::IsoDoc::I18n::Liquid if defined?(::IsoDoc::I18n::Liquid)
          filters.each { |filter| klass.include(filter) }
          method_names = filters.each_with_object(::Set.new) do |filter, acc|
            acc.merge(filter.public_instance_methods.map(&:to_s))
          end.freeze
          const_set(:LIQUID_FILTER_METHODS, method_names)
          filter_methods = Ractor.make_shareable(proc do
            Metanorma::Compile::RactorSeal::LIQUID_FILTER_METHODS
          end)
          klass.define_singleton_method(:filter_methods, &filter_methods)
          @liquid_strainer_class = klass
          return unless defined?(::Metanorma::Html::TEMPLATES_ROOT)

          @liquid_templates_root = ::Metanorma::Html::TEMPLATES_ROOT.dup.freeze
        end

        # IsoDoc::I18n lazily defines label accessor methods on its class
        # (i18n.index, i18n.see, ...) when an instance first sees a label
        # key. Two worker Ractors doing that concurrently mutate a shared
        # class and crash the VM (Ruby 4.0 segfault in Object#methods), so
        # every shipped pack's accessors are defined here in the main
        # Ractor; workers only read them.
        def seal_i18n_labels!
          require "isodoc/i18n"
          ::IsoDoc::I18n.define_pack_label_accessors!
        end

        # Liquid::Condition keeps its operator table and method-literal
        # table in class variables (@@operators / @@method_literals), and a
        # non-main Ractor cannot read any class variable. Snapshot both as
        # shareable values; LiquidConditionSeal serves them in workers.
        def seal_liquid_condition!
          return unless defined?(::Liquid::Condition)

          @sealed_liquid_condition_operators =
            Ractor.make_shareable(::Liquid::Condition.operators)
          @sealed_liquid_condition_literals =
            Ractor.make_shareable(
              ::Liquid::Condition.class_variable_get(:@@method_literals),
            )
        end

        # Lutaml::Model serialisable classes serve worker Ractors from a
        # shareable snapshot of their attribute and mapping metadata
        # (publish_ractor_metadata!). The snapshot is refreshed on each
        # `attribute` declaration, but not after import_model_attributes /
        # import_model_mappings — Relaton::Bib::Contributor imports
        # ContributionInfo after its own attributes, and a worker then sees
        # the pre-import snapshot ("Attribute 'person' not found"). Load the
        # Relaton models in main and republish every loaded model's snapshot.
        def seal_lutaml_models!
          return unless defined?(::Lutaml::Model::Serializable)

          force_load_namespace(::Relaton) if defined?(::Relaton)
          ObjectSpace.each_object(Class) do |klass|
            next unless klass < ::Lutaml::Model::Serializable
            next unless klass.respond_to?(:publish_ractor_metadata!)

            klass.publish_ractor_metadata!
          end
        end

        # Liquid::Drop.invokable_methods memoizes the whitelist Set on the
        # drop class on first invocation; a worker may not set that class
        # ivar (Liquid swallows the error and renders "Liquid error:
        # internal"). Prime and freeze the whitelist for every loaded drop.
        def seal_liquid_drops!
          return unless defined?(::Liquid::Drop)

          ObjectSpace.each_object(Class) do |klass|
            next unless klass < ::Liquid::Drop
            next unless klass.respond_to?(:invokable_methods)

            Ractor.make_shareable(klass.invokable_methods)
          end
        end

        # Resolve every constant (autoloads included) under +root+ so the
        # seal sees lazily loaded model classes. Load failures are skipped.
        def force_load_namespace(root)
          seen = {}
          queue = [root]
          until queue.empty?
            mod = queue.shift
            next if seen[mod]

            seen[mod] = true
            mod.constants(false).each do |name|
              value = begin
                mod.const_get(name, false)
              rescue StandardError, LoadError
                next
              end
              next unless value.is_a?(Module)
              next unless value.name&.start_with?("#{root.name}::")

              queue << value
            end
          end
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
          if defined?(::Gem::Specification)
            ::Gem::Specification.singleton_class.prepend(SpecificationSeal)
          end
          if defined?(::Gem)
            ::Gem.singleton_class.prepend(GemLoadedSpecsSeal)
          end
          if defined?(::Relaton::Logger)
            ::Relaton::Logger.singleton_class.prepend(RelatonLoggerSeal)
          end
          install_weakref_seal!
          install_relaton_scraper_seal!
          install_relaton_db_seal!
          install_cgi_escape_seal!
          ::Metanorma.singleton_class.prepend(VersionedSeal)
          ::Metanorma::Registry.singleton_class.prepend(RegistrySeal)
          if @sealed_flavors
            ::Metanorma::Core::Flavors.singleton_class.prepend(FlavorsSeal)
          end
        end

        def install_weakref_seal!
          require "weakref"
          ::WeakRef.prepend(WeakRefSeal)
        rescue LoadError
          nil
        end

        def install_relaton_scraper_seal!
          { "relaton/gb/gb_scraper" => :GbScraper,
            "relaton/gb/t_scraper" => :TScraper }.each do |path, const_name|
            require path
            mod = ::Relaton::Gb.const_get(const_name)
            mod.singleton_class.prepend(RelatonGbScraperSeal)
          rescue LoadError, NameError
            nil
          end
          seal_relaton_gb_prefixes!
        end

        def install_relaton_db_seal!
          require "relaton/db"
          ::Relaton::Db.prepend(RelatonDbFetchSeal)
        rescue LoadError
          nil
        end

        def seal_relaton_gb_prefixes!
          return unless defined?(::Relaton::Gb::GbScraper)

          seal_namespace_constants!(::Relaton::Gb, tolerant: true)
          ::Relaton::Gb::GbScraper.prefix(nil)
          data = ::Relaton::Gb::GbScraper.instance_variable_get(:@prefixes)
          Ractor.make_shareable(data)
          unless const_defined?(:GB_PREFIXES, false)
            const_set(:GB_PREFIXES, data)
          end
        rescue StandardError, Ractor::Error
          nil
        end

        def install_cgi_escape_seal!
          require "cgi"
          ::CGI.prepend(CGIEscapeSeal)
          ::CGI.singleton_class.prepend(CGIEscapeSeal)
        rescue LoadError
          nil
        end
      end

      # CGI.unescape defaults its encoding argument to the class variable
      # @@accept_charset, which a worker Ractor cannot read; pass the
      # default explicitly.
      module CGIEscapeSeal
        def unescape(string, encoding = nil)
          return super if Ractor.current == Ractor.main

          super(string, encoding || ::Encoding::UTF_8)
        end

        def unescapeURIComponent(string, encoding = nil)
          return super if Ractor.current == Ractor.main

          super(string, encoding || ::Encoding::UTF_8)
        end
      end

      # Ruby's WeakRef keeps its referents in a class variable (@@__map),
      # which a worker Ractor cannot read or write. A worker WeakRef keeps
      # a strong reference instead: the referent lives for one document
      # compile in that worker, which is fine for its short lifetime.
      module WeakRefSeal
        def initialize(orig)
          return super if Ractor.current == Ractor.main

          if orig.equal?(true) || orig.equal?(false) || orig.nil?
            @delegate_sd_obj = orig
          else
            @__worker_strong_ref__ = orig
          end
        end

        def __getobj__(&block)
          return super if Ractor.current == Ractor.main

          return @__worker_strong_ref__ if defined?(@__worker_strong_ref__)
          return @delegate_sd_obj if defined?(@delegate_sd_obj)

          Kernel.raise(::WeakRef::RefError,
                       "Invalid Reference - probably recycled",
                       Kernel.caller(2))
        end

        def weakref_alive?
          return super if Ractor.current == Ractor.main

          defined?(@__worker_strong_ref__) || defined?(@delegate_sd_obj)
        end
      end

      # Relaton scrapers memoize their HTTP agent in a module ivar; a
      # worker cannot set it, so keep the agent in the Ractor's local slot.
      module RelatonGbScraperSeal
        def agent
          return super if Ractor.current == Ractor.main

          Ractor.current[:__metanorma_relaton_gb_agent__] ||=
            ::Relaton::Core::HttpAgent.new
        end

        # Scraper#prefix memoizes the prefixes table in a module ivar
        # (GbScraper and TScraper extend Scraper); a worker reads the
        # shared frozen snapshot.
        def prefix(pref)
          return super if Ractor.current == Ractor.main

          ::Metanorma::Compile::RactorSeal::GB_PREFIXES[pref]
        end
      end

      # Relaton::Db#fetch_async spawns a thread pool inside the calling
      # Ractor; a Thread doing OpenSSL certificate verification inside a
      # worker Ractor segfaults on Ruby 4.0.10. A worker fetches inline
      # and delivers the same result to the completion block.
      module RelatonDbFetchSeal
        def fetch_async(ref, year = nil, opts = {}, &block)
          return super if Ractor.current == Ractor.main

          stdclass = async_route(ref)
          unless stdclass
            block&.call(nil)
            return nil
          end
          result = begin
            fetch(ref, year, opts)
          rescue ::Relaton::RequestError, ::Relaton::NotInLocalStoreError => e
            e
          rescue StandardError => e
            if unreadable_reference?(e)
              ::Relaton::Db::Util.info "`#{ref}` -- #{e.message}"
            else
              ::Relaton::Db::Util.error "`#{ref}` -- #{e.message}"
            end
            nil
          rescue Exception => e
            ::Relaton::Db::Util.error "`#{ref}` -- #{e.class}: #{e.message}"
            nil
          end
          block&.call(result)
          nil
        end
      end

      # Faraday's middleware registries and mutexes live in module ivars
      # that a worker may not write. A worker keeps its own mutable copy
      # of each registry (seeded from the frozen main snapshot) and its
      # own Mutex.
      module FaradayRegistrySeal
        def registered_middleware
          return super if Ractor.current == Ractor.main

          cache = (Ractor.current[:__faraday_registries__] ||= {})
          cache[self] ||= begin
            snapshot = instance_variable_get(:@__ractor_registered_middleware__)
            (snapshot || {}).dup
          end
        end

        def middleware_mutex(&block)
          return super if Ractor.current == Ractor.main

          mutex = (Ractor.current[:__faraday_middleware_mutex__] ||= ::Monitor.new)
          mutex.synchronize(&block)
        end
      end

      # Faraday::RackBuilder::Handler::REGISTRY is a process-wide
      # AdapterRegistry (with a Monitor and mutable Hash) that a worker
      # cannot read as a constant; a worker uses its own AdapterRegistry.
      module FaradayHandlerSeal
        def initialize(klass, *args, **kwargs, &block)
          return super if Ractor.current == Ractor.main

          @name = klass.to_s
          worker_registry.set(klass) if klass.respond_to?(:name)
          @args = args
          @kwargs = kwargs
          @block = block
        end

        def klass
          return super if Ractor.current == Ractor.main

          worker_registry.get(@name)
        end

        private

        def worker_registry
          Ractor.current[:__faraday_handler_registry__] ||=
            ::Faraday::AdapterRegistry.new
        end
      end

      # Faraday::Utils memoizes Kernel.method(:URI) in a module ivar,
      # which a worker cannot read; the parser is per-Ractor.
      module FaradayUtilsSeal
        def default_uri_parser
          return super if Ractor.current == Ractor.main

          Ractor.current[:__faraday_uri_parser__] ||= ::Kernel.method(:URI)
        end

        def default_uri_parser=(parser)
          return super if Ractor.current == Ractor.main

          Ractor.current[:__faraday_uri_parser__] =
            if parser.respond_to?(:call) || parser.nil?
              parser
            else
              parser.method(:parse)
            end
        end
      end

      # Faraday::Utils::Headers memoizes symbol keys (under a Mutex) in a
      # Hash default proc; this frozen stateless equivalent is shareable.
      class FaradayHeaderKeyMap
        def [](key)
          return key if key.respond_to?(:to_str)
          return "ETag" if key == :etag

          key.to_s.split("_").each(&:capitalize!).join("-")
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

      # Ruby's String#unicode_normalize uses the stdlib UnicodeNormalize
      # implementation whose mutable regexps and memo hashes a worker Ractor
      # may not read; in a worker it normalizes through the frozen tables
      # instead (see .worker_unicode_normalize).
      module StringUnicodeNormalizeSeal
        def unicode_normalize(form = :nfc)
          return super if Ractor.current == Ractor.main

          Metanorma::Compile::RactorSeal.worker_unicode_normalize(self, form)
        end
      end

      # Liquid::Environment.default memoises a mutable Environment in a
      # module ivar; a worker builds its own default. And a worker cannot
      # create the strainer template class (the inherited hook writes a
      # class ivar), so initialize uses the class the main Ractor sealed
      # (see .seal_liquid!); register_filter is then a no-op (the filter is
      # already included).
      module LiquidEnvironmentSeal
        def default
          return super if Ractor.current == Ractor.main

          ::Metanorma::Context.current.fetch(:metanorma_liquid_environment) do
            Metanorma::Compile::RactorSeal.build_liquid_environment
          end
        end

        def initialize
          if Ractor.current == Ractor.main
            return super
          end

          @tags = ::Liquid::Tags::STANDARD_TAGS.dup
          @error_mode = :lax
          @strainer_template =
            Metanorma::Compile::RactorSeal.liquid_strainer_class
          @exception_renderer = ->(exception) { exception }
          @file_system = ::Liquid::BlankFileSystem.new
          @default_resource_limits = ::Liquid::Const::EMPTY_HASH
          @strainer_template_class_cache = {}
        end
      end

      # Liquid::Condition reads two class variables: @@operators (the
      # operator dispatch table) and @@method_literals (blank/empty
      # literals). A non-main Ractor cannot read any class variable; serve
      # both from the shareable copies sealed in main (see
      # .seal_liquid_condition!).
      module LiquidConditionSeal
        def operators
          return super if Ractor.current == Ractor.main

          Metanorma::Compile::RactorSeal.sealed_liquid_condition_operators
        end

        def parse_expression(parse_context, markup, safe: false)
          return super if Ractor.current == Ractor.main

          literal = Metanorma::Compile::RactorSeal
            .sealed_liquid_condition_literals[markup]
          literal || parse_context.parse_expression(markup, safe: safe)
        end
      end

      # Worker-side Metanorma.versioned: answers from the module map sealed
      # in main instead of walking every constant (see
      # .seal_versioned_modules!).
      module VersionedSeal
        def versioned(_mod, flavour)
          return super if Ractor.current == Ractor.main

          mod = Metanorma::Compile::RactorSeal
            .sealed_versioned_modules[flavour.to_s]
          mod ? [mod] : []
        end
      end

      # relaton's logger configuration is a module-level singleton whose
      # logger pool is per-document (metanorma installs a :my_logger
      # StringIO log per compile); a worker keeps its own configuration on
      # its Metanorma::Context.
      module RelatonLoggerSeal
        def configuration
          return super if Ractor.current == Ractor.main

          ::Metanorma::Context.current.relaton_logger_configuration ||=
            ::Relaton::Logger::Configuration.new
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

      # Worker-side converter lookup: reads the sealed table instead of
      # DefaultFactory's @@registry / @@catch_all.
      module ConverterFactorySeal
        def for(backend)
          return super if Ractor.current == Ractor.main

          Metanorma::Compile::RactorSeal.converter_for(backend)
        end

        def register(converter, *backends)
          Ractor.current == Ractor.main or
            raise Metanorma::Compile::RactorSeal::SealError,
                  Metanorma::Compile::RactorSeal::WORKER_REGISTRATION_ERROR
          super
        end

        def unregister_all
          Ractor.current == Ractor.main or
            raise Metanorma::Compile::RactorSeal::SealError,
                  Metanorma::Compile::RactorSeal::WORKER_REGISTRATION_ERROR
          super
        end
      end

      # Worker-side read of the extension groups: the module ivar @groups
      # is unshareable because it holds registration Procs.
      module ExtensionsSeal
        def groups
          return super if Ractor.current == Ractor.main

          Metanorma::Compile::RactorSeal.sealed_extension_groups
        end

        def register(*args)
          Ractor.current == Ractor.main or
            raise Metanorma::Compile::RactorSeal::SealError,
                  Metanorma::Compile::RactorSeal::WORKER_REGISTRATION_ERROR
          super
        end
      end

      # Asciidoctor memoises the inline-macro regexp in the class variable
      # @@rx_cache (extensions.rb:628-639), which a worker may not read.
      # Rebuild the regexp instead; the per-instance @config[:regexp]
      # memo already keeps it once per processor configuration.
      module InlineMacroProcessorSeal
        def resolve_regexp(name, format)
          return super if Ractor.current == Ractor.main

          unless ::Asciidoctor::MacroNameRx.match?(name)
            raise ::ArgumentError, %(invalid name for inline macro: #{name})
          end

          /\\?#{name}:#{format == :short ? '(){0}' : '(\S+?)'}\[(|#{::Asciidoctor::CC_ANY}*?[^\\])\]/
        end
      end

      # A worker's answer to Gem::Specification.find_by_name: only the gem
      # directory is ever consulted by flavor code.
      class SealedGemSpec
        attr_reader :name, :gem_dir

        def initialize(name, gem_dir)
          @name = name
          @gem_dir = gem_dir
          freeze
        end

        def full_gem_path
          gem_dir
        end
      end

      # RubyGems 4 memoises the specification index on Gem::Specification
      # class ivars, which a worker cannot read; a worker answers
      # find_by_name from the sealed name -> gem_dir table and reads
      # Gem.loaded_specs from the sealed snapshot.
      module SpecificationSeal
        def find_by_name(name, *_requirements)
          return super if Ractor.current == Ractor.main

          dir = Metanorma::Compile::RactorSeal.sealed_gem_dirs[name.to_s]
          dir or raise ::Gem::MissingSpecError.new(name, ">= 0")
          Metanorma::Compile::RactorSeal::SealedGemSpec.new(name.to_s, dir)
        end
      end

      module GemLoadedSpecsSeal
        def loaded_specs
          return super if Ractor.current == Ractor.main

          Metanorma::Compile::RactorSeal.sealed_gem_specs
        end
      end

      # LoggerManager memoises one Logger in @logger and rewrites its own
      # singleton class on first call (logging.rb:94-118) — neither works
      # from a worker. A worker logs through its Metanorma::Context logger
      # (the per-document sink), or a fresh Logger on +pipe+ when the
      # Context has none bound.
      module LoggerManagerSeal
        def logger(pipe = $stderr)
          return super if Ractor.current == Ractor.main

          context = ::Metanorma::Context.current
          context.logger ||= ::Logger.new(pipe)
        end
      end

      # SafeMode.name_for_value / .names read the @names_by_value class
      # ivar (asciidoctor.rb:90-102); read the sealed copy in a worker.
      module SafeModeSeal
        def name_for_value(value)
          return super if Ractor.current == Ractor.main

          Metanorma::Compile::RactorSeal.sealed_safe_mode_names[value]
        end

        def names
          return super if Ractor.current == Ractor.main

          Metanorma::Compile::RactorSeal.sealed_safe_mode_names.values
        end
      end
    end
  end
end
