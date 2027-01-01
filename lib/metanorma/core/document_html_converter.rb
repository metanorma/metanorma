# frozen_string_literal: true

require "pathname"
require_relative "presentation_model_cache"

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

      attr_reader :flavor, :model_cache, :options

      def initialize(flavor, model_cache: nil)
        @flavor = flavor
        @model_cache = model_cache
        @options = {}
      end

      def configure(**options)
        @options.merge!(options.reject { |_key, value| value.nil? })
        self
      end

      # +model+ is a pre-parsed document model; when given, the XML is not
      # parsed again. +debug+ returns the HTML without writing it.
      def convert(input_filename, file = nil, debug = false,
                  output_filename = nil, model: nil)
        document = model ||
          parse_document(file || read_input(input_filename))
        html = render_html(document)
        return html if debug

        write_html(input_filename, output_filename, html)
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

      def read_input(input_filename)
        File.read(input_filename, encoding: "UTF-8")
      end

      def render_html(document)
        renderer = renderer_for(document)
        renderer.new.generate_full_document(
          document, **render_options(document)
        )
      end

      def renderer_for(document)
        renderer = Flavors.renderer_for(
          document, format: :html, flavor: flavor,
                    **options.slice(*RESOLVER_OPTIONS)
        )
        return renderer if renderer

        raise ArgumentError, "No document HTML renderer registered for " \
                             "#{flavor}"
      end

      def write_html(input_filename, output_filename, html)
        base = Pathname.new(input_filename).sub_ext("")
          .sub(/\.presentation$/, "").to_s
        File.write(output_filename || "#{base}.html", html, encoding: "UTF-8")
      end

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
        model_class = document_model_class
        xml = xml.to_xml if xml.respond_to?(:to_xml)
        cache = model_cache || PresentationModelCache.current
        return model_class.from_xml(xml) unless cache

        cache.fetch_model(xml, model_class) { model_class.from_xml(xml) }
      end

      def document_model_class
        model = Flavors.model_root_class_for(flavor)
        unless model.respond_to?(:from_xml)
          raise ArgumentError,
                "No XML document model registered for #{flavor}"
        end
        model
      end
    end
  end
end
