# frozen_string_literal: true

module Metanorma
  class Compile
    module RactorSeal
      # Marker constant for autoload of ThirdPartySeals seals.
      module ThirdPartySeals; end

      class << self
        def install_faraday_registry_seal!
          seal_faraday_headers_key_map!
          [::Faraday::Middleware, ::Faraday::Adapter,
           ::Faraday::Request, ::Faraday::Response].each do |mod|
            mod.singleton_class.prepend(FaradayRegistrySeal)
          end
          ::Faraday::RackBuilder::Handler.prepend(FaradayHandlerSeal)
          ::Faraday::Utils.singleton_class.prepend(FaradayUtilsSeal)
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
          data = ::Relaton::Context.current.fetch(:gb_scraper_prefixes)
          Ractor.make_shareable(data)
          unless const_defined?(:GB_PREFIXES, false)
            const_set(:GB_PREFIXES, data)
          end
        rescue StandardError, Ractor::Error
          nil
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

        # Faraday::Utils::Headers::KeyMap is a Hash whose default proc closes
        # over a Mutex and mutates the hash; a worker cannot read it. A
        # stateless frozen map computes the same names.
        def seal_faraday_headers_key_map!
          headers = ::Faraday::Utils::Headers
          return unless headers.const_defined?(:KeyMap, false)

          headers.module_eval { remove_const(:KeyMap) }
          headers.const_set(:KeyMap, FaradayHeaderKeyMap.new.freeze)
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

        # Extension groups are evaluated lazily when a document activates
        # them, so the plugin processor classes named inside them are not
        # loaded yet when seal! runs. A class first loaded in a worker
        # cannot have its option defaults sealed there; resolve the
        # plugins' autoloads in main before seal_processor_configs! so
        # every processor class an extension group will name is loaded
        # here and its config frozen.
        def seal_plugin_autoloads!
          return unless defined?(::Metanorma::Plugin)

          root = ::Metanorma::Plugin
          queue = [root]
          seen = {}
          until queue.empty?
            mod = queue.shift
            next if seen[mod]

            seen[mod] = true
            mod.constants(false).each do |name|
              value = plugin_constant(mod, name)
              value.is_a?(Module) and
                value.name&.start_with?("#{root.name}::") and
                queue << value
            end
          end
        end

        # Resolving an autoload loads its file in the main Ractor. Some
        # optional plugin dependencies may be absent; leave those
        # constants unresolved rather than failing the seal.
        def plugin_constant(mod, name)
          mod.const_get(name, false)
        rescue NameError, LoadError
          nil
        end

        # Asciidoctor::Extensions::Processor.config memoises @config ||= {}
        # per processor class (extensions.rb:44), and Processor#initialize
        # reads it on every document. Pre-initialise and freeze every
        # loaded processor class's config in main so a worker never assigns
        # the class ivar nor reads an unshareable one. A processor class that
        # was not loaded when this runs is served by ProcessorConfigSeal.
        def seal_processor_configs!
          queue = [::Asciidoctor::Extensions::Processor]
          until queue.empty?
            klass = queue.shift
            queue.concat(klass.subclasses)
            Ractor.make_shareable(klass.config)
          end
        end

        # A worker reads a processor config that never became shareable (its
        # class first asked for its config after sealing, see
        # ProcessorConfigSeal); say so instead of dropping the option
        # defaults silently.
        def warn_unshareable_processor_config(klass)
          logger = ::Metanorma::Context.current.logger
          return unless logger

          logger.warn(
            "Asciidoctor extension processor #{klass} config is not " \
            "shareable with worker Ractors; its option defaults are " \
            "unavailable there (call Metanorma::Compile::RactorSeal.seal! " \
            "after the processor class is loaded)",
          )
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

        # Liquid::Drop.invokable_methods memoizes the whitelist Set on the
        # drop class on first invocation; a worker may not set that class
        # ivar (Liquid swallows the error and renders "Liquid error:
        # internal"). Prime and freeze the whitelist for every loaded drop;
        # a drop first loaded in a worker computes its whitelist per Ractor
        # (see LiquidDropSeal).
        def seal_liquid_drops!
          return unless defined?(::Liquid::Drop)

          ObjectSpace.each_object(Class) do |klass|
            next unless klass < ::Liquid::Drop
            next unless klass.respond_to?(:invokable_methods)

            Ractor.make_shareable(klass.invokable_methods)
          end
        end

        # The whitelist Liquid::Drop#invokable_methods would compute for
        # +klass+ (drop.rb:70-80), without memoising it on the class — the
        # memo write is what a worker Ractor may not do.
        def build_liquid_invokable_methods(klass)
          blacklist = ::Liquid::Drop.public_instance_methods + [:each]
          if klass.include?(::Enumerable)
            blacklist += ::Enumerable.public_instance_methods
            blacklist -= %i(sort count first min max)
          end
          whitelist = [:to_liquid] + (klass.public_instance_methods - blacklist)
          ::Set.new(whitelist.map(&:to_s))
        end

        # Worker Ractors read Lutaml::Model attribute and mapping metadata
        # from the shareable snapshot the class publishes
        # (publish_ractor_metadata!); a worker cannot trigger an autoload,
        # so the Relaton models are loaded here, in the main Ractor. The
        # snapshot tracks every declaration by itself — attribute, mapping,
        # and imports (import_model_attributes republishes since lutaml
        # 0.12.49) — so nothing needs republishing after loading.
        def seal_lutaml_models!
          return unless defined?(::Lutaml::Model::Serializable)

          force_load_namespace(::Relaton) if defined?(::Relaton)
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

        def seal_third_party_constants!
          seal_namespace_constants!(::HTMLEntities)
          seal_html_entities!
          seal_namespace_constants!(::UUIDTools, tolerant: true) if
            defined?(::UUIDTools)
          require "japanese_calendar"
          seal_japanese_calendar!
          seal_faraday!
          seal_namespace_constants!(::Liquid, tolerant: true) if
            defined?(::Liquid)
          seal_namespace_constants!(::Relaton::Render, tolerant: true) if
            defined?(::Relaton::Render)
          # gb-agencies keeps its agency tables in class-level constants
          # (GbAgencies::Agencies::NATIONAL, SECTOR, LOCAL), read by the
          # Relaton GB scraper from a worker. Seal the namespace so those
          # tables reach workers as shareable data.
          defined?(::GbAgencies) and
            seal_namespace_constants!(::GbAgencies, tolerant: true)
          begin
            require "tokenizer"
          rescue LoadError
            nil
          end
          # WhitespaceTokenizer keeps its split-character tables in
          # mutable array constants (SIMPLE_PRE, SIMPLE_POST, PAIR_PRE,
          # PAIR_POST, PRE_N_POST), read on every #tokenize (the ISO/GB
          # House Style text checks), and FS is a private Regexp constant.
          # Seal the namespace constants and FS so a worker can tokenize.
          defined?(::Tokenizer) and
            seal_namespace_constants!(::Tokenizer, tolerant: true)
          return unless defined?(::Tokenizer::WhitespaceTokenizer)

          seal_private_constant!(::Tokenizer::WhitespaceTokenizer, :FS)
        end

      # Ruby's WeakRef keeps its referents in a class variable (@@__map),
      # which a worker Ractor cannot read or write. A worker WeakRef keeps
      # a strong reference instead: the referent lives for one document
      # compile in that worker, which is fine for its short lifetime.

      end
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

        # Faraday::Utils#unescape calls CGI.unescape, whose default
        # encoding argument reads a class variable a worker cannot read.
        def unescape(str)
          return super if Ractor.current == Ractor.main

          ::Metanorma::Utils.uri_component_decode(str.to_s)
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

      # Liquid::Drop.invokable_methods memoises the whitelist Set on the drop
      # class (drop.rb:70-80); a worker may not write that class ivar, and
      # Liquid turns the IsolationError into "Liquid error: internal". A
      # worker reads the whitelist .seal_liquid_drops! froze in main and
      # computes its own for a drop class that was not loaded when sealing
      # ran.
      module LiquidDropSeal
        def invokable_methods
          return super if Ractor.current == Ractor.main

          sealed_whitelist || worker_whitelist
        end

        private

        # The whitelist .seal_liquid_drops! froze for this class, or nil when
        # the class has none a worker may read.
        def sealed_whitelist
          return unless instance_variable_defined?(:@invokable_methods)

          instance_variable_get(:@invokable_methods)
        rescue Ractor::IsolationError
          nil
        end

        # Recomputing the whitelist is equivalent to reading the memo: it is
        # derived from the class's public instance methods, so nothing is
        # lost when the class was not primed in main.
        def worker_whitelist
          ::Metanorma::Context.current
            .fetch([:liquid_invokable_methods, self]) do
              Ractor.make_shareable(
                Metanorma::Compile::RactorSeal
                  .build_liquid_invokable_methods(self),
              )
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

        # Asciidoctor::Extensions.next_auto_id counts the unnamed extension
        # groups in the @auto_id module ivar (extensions.rb:1475), which a
        # worker may neither read nor write; a worker counts in its own
        # Context instead. Main-Ractor numbering is untouched.
        def next_auto_id
          return super if Ractor.current == Ractor.main

          ::Metanorma::Context.current
            .next_counter(:asciidoctor_extension_auto_id)
        end

        def register(*args)
          Ractor.current == Ractor.main or
            raise Metanorma::Compile::RactorSeal::SealError,
                  Metanorma::Compile::RactorSeal::WORKER_REGISTRATION_ERROR
          super
        end
      end

      # Asciidoctor::Extensions::Processor.config memoises @config ||= {} on
      # the processor class (extensions.rb:44) and Processor#initialize reads
      # it for every extension instance — including the unnamed processors a
      # Registry builds from a registration block. A worker may not write a
      # class ivar, so it returns the config .seal_processor_configs! froze in
      # main and, for a processor class that was not loaded when sealing ran,
      # keeps a config of its own.
      module ProcessorConfigSeal
        def config
          return super if Ractor.current == Ractor.main

          sealed_config || worker_config
        end

        private

        # The config the main Ractor froze for this class, or nil when the
        # class has none a worker may read.
        def sealed_config
          return unless instance_variable_defined?(:@config)

          instance_variable_get(:@config)
        rescue Ractor::IsolationError
          # The class first asked for its config in main after sealing, so it
          # never became shareable: this Ractor starts from an empty config,
          # without the option defaults declared in main.
          Metanorma::Compile::RactorSeal.warn_unshareable_processor_config(self)
          nil
        end

        def worker_config
          ::Metanorma::Context.current
            .fetch([:asciidoctor_processor_config, self]) { {} }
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
