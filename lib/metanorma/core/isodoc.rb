# frozen_string_literal: true

require "asciidoctor"
require_relative "flavor_loader"

module Metanorma
  module Core
    # Construction and initialisation of an isodoc converter instance for a
    # given Metanorma flavor. Two entry points:
    #
    # - {.resolve_converter} — pick the right converter class for the
    #   flavor + output stage (presentation XML or HTML), instantiate it,
    #   and return a fresh, *uninitialised* converter.
    # - {.init} — wire i18n, metadata, and xref state onto an existing
    #   converter, returning it ready for use.
    #
    # Callers usually need both: +init(resolve_converter(flavor), ...)+.
    # The collection layer's +Util::isodoc_create+ is the canonical wrapper
    # around that pair.
    module Isodoc
      # Stand-in for the Asciidoctor +node+ argument that converters expect
      # when their +presentation_xml_converter+ / +html_converter+ factory
      # methods are invoked outside an actual Asciidoctor conversion. The
      # +attr+ and +attributes+ stubs return empty values so the factory
      # can run without a real document context.
      class EmptyNode
        # @param _ [String] attribute name (ignored).
        # @return [nil]
        def attr(_)
          nil
        end

        # @return [Hash] empty attribute set.
        def attributes
          {}
        end
      end

      # Initialise the i18n / metadata / xref state on an existing
      # converter. Mutates the converter in place and returns it.
      #
      # The converter must already implement the standard Metanorma
      # converter contract: +#init_i18n+, +#i18n_init+, +#metadata_init+,
      # +#meta+, +#xref_init+, +#xrefs+, and (optionally) +#info+.
      #
      # @param converter [Object] An IsoDoc-style converter instance,
      #   typically returned by {.resolve_converter}.
      # @param lang [String] BCP-47 language tag (e.g. "en").
      # @param script [String] ISO-15924 script tag (e.g. "Latn").
      # @param locale [String, nil] Optional BCP-47 locale tag for
      #   region-specific overrides.
      # @param i18nyaml [Hash, String, nil] Either a parsed i18n hash or
      #   a path to a YAML file. Forwarded to +init_i18n+.
      # @param punctuation [Hash, nil] The DocumentStyle punctuation binding
      #   (+profile+, +variant+, +overrides+). Forwarded to +init_i18n+.
      # @param xml [Moxml::Node, nil] If supplied, +converter.info+
      #   is invoked against it so document-level metadata can be primed.
      # @param localdir [String, nil] If supplied, wired into both
      #   +converter.meta+ and +converter.xrefs.klass+ so file lookups
      #   resolve relative to the right directory.
      # @return [Object] the same +converter+, fully initialised.
      def self.init(converter, lang:, script:, locale: nil,
                    i18nyaml: nil, punctuation: nil, xml: nil, localdir: nil,
                    fonts: nil)
        if defined?(DocumentHtmlConverter) && converter.is_a?(DocumentHtmlConverter)
          if punctuation
            variant = punctuation[:variant]
            Metanorma::Util.log(
              "Warning: the document's punctuation binding " \
              "(#{punctuation[:profile]}#{"/#{variant}" if variant}) is not " \
              "yet applied on the document HTML engine; rendered punctuation " \
              "follows the flavor pack bytes.", :warning,
            )
          end
          return converter.configure(lang: lang, script: script, locale: locale,
                                     i18nyaml: i18nyaml, localdir: localdir,
                                     fonts: fonts)
        end

        opts = { i18nyaml: i18nyaml, language: lang, script: script,
                 locale: locale }
        opts[:punctuation] = punctuation if punctuation
        converter.init_i18n(**opts)
        i18n = converter.i18n_init(lang, script, locale, i18nyaml)
        converter.metadata_init(lang, script, locale, i18n)
        converter.meta.localdir = localdir if localdir
        converter.xref_init(lang, script, nil, i18n, {})
        converter.xrefs.klass.meta = converter.meta
        converter.xrefs.klass.localdir = localdir if localdir
        converter.info(xml, nil) if xml
        converter
      end

      # Resolve the right IsoDoc converter for a given Metanorma flavor
      # and output stage, and return a fresh, *uninitialised* instance
      # of it. The flavor's gem (e.g. metanorma-iso) is autoloaded via
      # {Metanorma::Core::FlavorLoader.load_flavor} if it is not already
      # registered.
      #
      # @param flavor [Symbol, String] Metanorma flavor (e.g. +:iso+,
      #   +:standoc+) or a taste name resolvable to one.
      # @param presxml [Boolean] If true (default), return the flavor's
      #   presentation-XML converter; otherwise its HTML converter.
      # @param html_engine [Symbol, String, nil] Per-call HTML engine override;
      #   nil inherits the flavor/taste registration (the document engine
      #   by default; pass +:isodoc+ for the legacy IsoDoc HTML converter).
      # @param log [Metanorma::Utils::Log, nil] log a failed flavor gem
      #   load is recorded in, as a :parse Diagnostic, before the abort.
      # @return [Object] A legacy or document-model converter, ready to pass
      #   to {.init}. Both accept the established +convert+ signature.
      # @raise [RuntimeError] If no Asciidoctor converter is registered
      #   for the resolved flavor, or if the converter does not support
      #   the requested output stage.
      def self.resolve_converter(flavor, presxml: true, html_engine: nil,
                                 log: nil)
        resolved = Metanorma::Core::FlavorLoader.load_flavor(flavor, log: log)
        engine = Flavors.engine_for(flavor, kind: :html_engine,
                                           override: html_engine)
        html = presxml ? nil : engine_html_converter(flavor, engine)
        html || flavor_converter(resolved, presxml)
      end

      # The HTML converter the per-call engine selects, or nil when the
      # flavor converter's own #html_converter applies.
      #
      # The legacy render surfaces (collection rendering) pin the :isodoc
      # engine per call. It must not route through the flavor converter's
      # #html_converter, which resolves the document engine -- the flavor
      # converters carry no per-flavor legacy HTML converter since the
      # step16 engine switch.
      def self.engine_html_converter(flavor, engine)
        case engine
        when :document
          require_relative "document_html_converter"
          DocumentHtmlConverter.new(flavor)
        when :isodoc
          ::IsoDoc::HtmlConvert.new({})
        end
      end
      private_class_method :engine_html_converter

      # The flavor's registered Asciidoctor converter's presentation-XML
      # or HTML converter.
      def self.flavor_converter(resolved, presxml)
        conv_class = ::Asciidoctor::Converter.for(resolved.to_s) ||
          ::Asciidoctor::Converter.for(resolved) or
          raise "No Asciidoctor converter registered for #{resolved}"
        method_name = presxml ? :presentation_xml_converter : :html_converter
        conv_instance = conv_class.new(resolved.to_s, {})
        conv_instance.respond_to?(method_name) or
          raise "Flavor #{resolved} does not support " \
                "#{presxml ? 'presentation XML' : 'HTML'} conversion"
        conv_instance.send(method_name, EmptyNode.new)
      end
      private_class_method :flavor_converter

      # Convenience wrapper combining {.resolve_converter} and {.init}:
      # resolve the converter for +flavor+ and immediately initialise it
      # with the supplied i18n / metadata kwargs. Most callers want this
      # one-stop helper rather than the two-step form.
      #
      # @param flavor [Symbol, String] flavor or taste name; resolved via
      #   {Metanorma::Core::FlavorLoader.load_flavor}.
      # @param lang [String] BCP-47 language tag (e.g. "en").
      # @param script [String] ISO-15924 script tag (e.g. "Latn").
      # @param locale [String, nil] optional BCP-47 locale tag.
      # @param i18nyaml [Hash, String, nil] either a parsed i18n hash or
      #   a path to a YAML file. Forwarded to +init_i18n+.
      # @param xml [Moxml::Node, nil] if supplied, +converter.info+
      #   is invoked against it for metadata priming.
      # @param localdir [String, nil] wired into +converter.meta+ and
      #   +converter.xrefs.klass+ for relative file-lookup resolution.
      # @param presxml [Boolean] if true (default), return the flavor's
      #   presentation-XML converter; otherwise its HTML converter.
      # @return [Object] a fully initialised IsoDoc-style converter.
      # @see https://github.com/metanorma/metanorma/issues/558
      # +fonts+ ({ body:, header:, monospace: }) carries the document's own
      # font declarations to the document HTML engine, which overrides the
      # theme's font variables with them; the legacy converter takes its
      # fonts through its own options and ignores the argument.
      # +log+ is forwarded to {.resolve_converter}.
      def self.create(flavor, lang:, script:, locale: nil, i18nyaml: nil,
                      xml: nil, localdir: nil, presxml: true,
                      html_engine: nil, fonts: nil, log: nil)
        selection = {}
        selection[:html_engine] = html_engine unless html_engine.nil?
        selection[:log] = log unless log.nil?
        conv = resolve_converter(flavor, presxml: presxml, **selection)
        init(conv, lang: lang, script: script, locale: locale,
                   i18nyaml: i18nyaml, xml: xml, localdir: localdir,
                   fonts: fonts)
      end
    end
  end
end
