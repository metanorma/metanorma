# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  # The Mirror format: a lossless JSON projection of a Metanorma
  # document as a typed node tree (blocks, inlines, marks), for
  # renderers and tooling (the SMART document reader, the HTML JS
  # renderer, MKO payload provenance).
  #
  # This gem is format + mechanism only: node models, the handler
  # registry, the transformer walk, serializers, and the output
  # pipeline. Model knowledge (which document classes map to which
  # handlers, marks, renderers, id categories) is REGISTERED by the
  # model gems — metanorma-document and metanorma-standoc seed the
  # defaults at load time via the registration seams below.
  module Mirror
    class Error < StandardError; end

    autoload :VERSION, "#{__dir__}/mirror/version"
    autoload :SafeAttr, "#{__dir__}/mirror/safe_attr"
    autoload :MathUtil, "#{__dir__}/mirror/math_util"
    autoload :Metadata, "#{__dir__}/mirror/metadata"
    autoload :Model, "#{__dir__}/mirror/model"
    autoload :ClassTable, "#{__dir__}/mirror/class_table"
    autoload :HandlerResult, "#{__dir__}/mirror/handler_result"
    autoload :Transformer, "#{__dir__}/mirror/transformer"
    autoload :Rewriter, "#{__dir__}/mirror/rewriter"
    autoload :HandlerRegistry, "#{__dir__}/mirror/handler_registry"
    autoload :Handlers, "#{__dir__}/mirror/handlers"
    autoload :IdStrategy, "#{__dir__}/mirror/id_strategy"
    autoload :Output, "#{__dir__}/mirror/output"
    autoload :Serialization, "#{__dir__}/mirror/serialization"
    autoload :DefaultRegistry, "#{__dir__}/mirror/default_registry"

    DEFAULT_ID_STRATEGY = IdStrategy::Preserve.new

    # Registration seams. Model gems call these at load time so the
    # format layer stays free of model constants:

    # Handler entries for the default registry, in registration order.
    @default_hooks = []

    # The model gems seed the default registries when they load. Loading
    # them lazily keeps the large Components model graph out of a compile
    # that never projects a document to Mirror.
    def self.ensure_seeds_loaded!
      return if defined?(::Ractor) && ::Ractor.current != ::Ractor.main
      return if @seeds_loaded

      @seeds_loaded = true
      if defined?(::Metanorma::Document) &&
          ::Metanorma::Document.const_defined?(:MirrorSeed, false)
        ::Metanorma::Document::MirrorSeed.register
      end
      if defined?(::Metanorma::Standoc) &&
          ::Metanorma::Standoc.const_defined?(:MirrorSeed, false)
        ::Metanorma::Standoc::MirrorSeed.register
      end
    end

    def self.register_default(&block)
      @default_hooks << block
      publish_ractor_state!
    end

    def self.default_hooks
      ensure_seeds_loaded!
      Ractor.current == Ractor.main ? @default_hooks : @ractor_default_hooks
    end

    # Inline element classes -> mark builders (e.g. EmRawElement ->
    # emphasis mark).
    def self.mark_builders
      ensure_seeds_loaded!
      Ractor.current == Ractor.main ? (@mark_builders ||= ClassTable.new) : @ractor_mark_builders
    end

    # Inline element classes -> rich-HTML renderer lambdas (stem, xref,
    # link, eref, fn, span, br).
    def self.rich_html_renderers
      ensure_seeds_loaded!
      Ractor.current == Ractor.main ? (@rich_html_renderers ||= ClassTable.new) : @ractor_rich_html_renderers
    end

    # Inline element classes -> plain-text substitutions (TabElement ->
    # " ", BrElement -> "\n").
    def self.inline_text_substitutions
      ensure_seeds_loaded!
      Ractor.current == Ractor.main ? (@inline_text_substitutions ||= ClassTable.new) : @ractor_inline_text_substitutions
    end

    # Inline element classes -> SIMPLE_WRAPS mark types (see
    # Handlers::Inline::Catalog).
    def self.simple_inline_elements
      ensure_seeds_loaded!
      Ractor.current == Ractor.main ? (@simple_inline_elements ||= ClassTable.new) : @ractor_simple_inline_elements
    end

    # Element classes recognized as semx wrappers (cross-reference
    # carriers); payload is always true.
    def self.semx_elements
      ensure_seeds_loaded!
      Ractor.current == Ractor.main ? (@semx_elements ||= ClassTable.new) : @ractor_semx_elements
    end

    # The mixed-content walker for inline containers: an object
    # responding to each(element) { |node| } yielding semantic children
    # in document order (document seeds register
    # Components::Inline::SemanticContent).
    class << self
      attr_writer :inline_content_iterator

      def inline_content_iterator
        ensure_seeds_loaded!
        Ractor.current == Ractor.main ? @inline_content_iterator : @ractor_inline_content_iterator
      end
    end

    def self.default_registry
      if Ractor.current == Ractor.main
        ensure_seeds_loaded!
        @default_registry ||= build_default_registry
      else
        @ractor_default_registry
      end
    end

    def self.build_default_registry
      ensure_seeds_loaded!
      DefaultRegistry.build
    end

    # Publish shareable snapshots of the load-time registries for worker
    # Ractors. Called in the main Ractor after every registration.
    def self.publish_ractor_state!
      return unless Ractor.current == Ractor.main

      @ractor_default_hooks = Ractor.make_shareable(@default_hooks.dup.freeze)
      @ractor_mark_builders = table_ractor_snapshot(@mark_builders)
      @ractor_rich_html_renderers =
        table_ractor_snapshot(@rich_html_renderers)
      @ractor_inline_text_substitutions =
        table_ractor_snapshot(@inline_text_substitutions)
      @ractor_simple_inline_elements =
        table_ractor_snapshot(@simple_inline_elements)
      @ractor_semx_elements = table_ractor_snapshot(@semx_elements)
      @ractor_inline_content_iterator = @inline_content_iterator
      @ractor_default_registry = Ractor.make_shareable(build_default_registry)
    rescue Ractor::Error
      nil
    end

    def self.table_ractor_snapshot(table)
      (table || ClassTable.new).ractor_snapshot
    end
    private_class_method :table_ractor_snapshot
  end
end
