# frozen_string_literal: true

require "pathname"
require_relative "../document/xml_document"
require_relative "../presentation/document_handoff"

module Metanorma
  module Core
    # Bridge the established converter #convert signature to the document
    # model's HTML renderer. It deliberately does not impersonate IsoDoc's
    # metadata/xref initialization: the presentation model already owns labels.
    class DocumentHtmlConverter
      # Options a renderer resolver proc may receive. Everything else
      # (lang, script, localdir...) goes to the renderer's own call only.
      RESOLVER_OPTIONS = %i[theme].freeze

      # Methods of the IsoDoc converter surface that collection rendering
      # relies on; the document engine does not implement them.
      LEGACY_COLLECTION_METHODS = %i[
        populate_template docid_prefix info meta xrefs xref_init
        metadata_init i18n_init init_i18n
      ].freeze

      attr_reader :flavor, :options

      def initialize(flavor)
        @flavor = flavor
        @options = {}
      end

      def configure(**options)
        @options.merge!(options.reject { |_key, value| value.nil? })
        self
      end

      def convert(input_filename, file = nil, debug = false,
                  output_filename = nil)
        document = if file.nil?
                     document_from_handoff(input_filename)
                   end
        document ||= parse_document(file ||
          File.read(input_filename, encoding: "UTF-8"))
        renderer = Flavors.renderer_for(
          document, format: :html, flavor: flavor,
                    **options.slice(*RESOLVER_OPTIONS)
        )
        unless renderer
          raise ArgumentError,
                "No document HTML renderer registered for #{flavor}"
        end

        html = renderer.new.generate_full_document(
          document, **render_options(document)
        )
        return html if debug

        output_filename ||= Pathname.new(input_filename).sub_ext("")
          .sub(/\.presentation$/, "").to_s + ".html"
        File.write(output_filename, html, encoding: "UTF-8")
        html
      end

      # Not advertised via respond_to?: the document converter does not
      # implement these; calling one explains why.
      def method_missing(name, *args, &block)
        return super unless LEGACY_COLLECTION_METHODS.include?(name)

        raise NotImplementedError,
              "#{self.class.name}##{name} is not available with the " \
              "document HTML engine (flavor #{flavor.inspect}); " \
              "collection rendering uses " \
              "Metanorma::Collection::Util::MetadataConverter for them"
      end

      def respond_to_missing?(name, include_private = false)
        super
      end

      private

      # A taste has no renderer of its own: its base flavor's renderer
      # serves it, and a base renderer may pin its own theme without asking
      # which taste the document is (metanorma-iso's does). The flavor table
      # is what tells tastes apart, so it hands the taste's theme to the
      # renderer. A theme the caller chose always wins.
      def render_options(document)
        return options if options.key?(:theme)

        theme = taste_theme(document)
        theme ? options.merge(theme: theme) : options
      end

      def taste_theme(document)
        taste = Flavors.flavor_for(document)
        return nil unless taste_theme_available?(taste)

        Metanorma::Html::Theme.load(taste.name.to_s)
      rescue ArgumentError => e
        # The taste's theme may extend a parent from a consumer-declared
        # flavor gem that is not installed (oiml-cs extends oiml): render
        # with the renderer's own theme rather than abort the conversion.
        warn_theme_fallback(taste, e)
      end

      def taste_theme_available?(entry)
        entry&.taste? && defined?(Metanorma::Html::Theme) &&
          Metanorma::Html::Theme.available_theme_names
            .include?(entry.name.to_s)
      end

      def warn_theme_fallback(taste, error)
        warn "metanorma: HTML theme for taste #{taste.name} not loaded " \
             "(#{error.message}); the #{taste.base_flavor} renderer's own " \
             "theme is used"
        nil
      end

      def parse_document(xml)
        model = model_class!
        xml = xml.to_xml if xml.respond_to?(:to_xml)
        Metanorma::Document::HtmlMathHydrationCache.with_cache do
          document = model.from_xml(xml)
          Metanorma::Document::HtmlMathHydrationCache.prefetch_serialized_math
          document
        end
      end

      # Take the handed-over DOM in its own frame so the wrapper and its
      # caches are not left in the caller's frame while the presentation
      # model renders.
      def document_from_handoff(input_filename)
        handoff = Metanorma::Presentation::DocumentHandoff
          .take(input_filename)
        return unless handoff

        parse_handoff_document(handoff)
      end

      # Hydrate the presentation model directly from the transformed DOM
      # handed over by the presentation converter, without serializing
      # and re-parsing presentation XML. Falls back to text hydration when
      # the plan walk cannot handle this document.
      def parse_handoff_document(handoff)
        model = model_class!
        native = handoff.respond_to?(:native) ? handoff.native : handoff
        if defined?(Lutaml::Xml::Leptris::PlanWalk) &&
            Lutaml::Xml::Leptris::PlanWalk.respond_to?(:from_document)
          hydrated = hydrate_handoff_with_math_cache(model, native)
          if hydrated
            Metanorma::Document::XMLDocument.release(handoff)
            return hydrated
          end
        end
        xml = handoff.respond_to?(:to_xml) ? handoff.to_xml : handoff
        document = parse_document(xml)
        Metanorma::Document::XMLDocument.release(handoff)
        document
      end

      # Keep the HTML math hydration cache and parallel stem serialization
      # prefetch active on the direct DOM hydration lane too; the text
      # lane wraps them around model.from_xml.
      def hydrate_handoff_with_math_cache(model, native)
        unless defined?(Metanorma::Document::HtmlMathHydrationCache)
          return Lutaml::Xml::Leptris::PlanWalk.from_document(model, native)
        end

        Metanorma::Document::HtmlMathHydrationCache.with_cache do
          document = Lutaml::Xml::Leptris::PlanWalk.from_document(model, native)
          Metanorma::Document::HtmlMathHydrationCache.prefetch_serialized_math
          document
        end
      end

      def model_class!
        model = Flavors.model_root_class_for(flavor)
        unless model && model.respond_to?(:from_xml)
          raise ArgumentError,
                "No XML document model registered for #{flavor}"
        end
        model
      end
    end
  end
end
