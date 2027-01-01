# frozen_string_literal: true

module Metanorma
  module Document
    # Per-document cache for MathML model hydration in the HTML document
    # engine. Standards repeat formulas (and their subexpressions) heavily;
    # identical MathML source nodes hydrate to identical, read-only model
    # trees. The cache is scoped to one DocumentHtmlConverter#parse_document
    # call and cleared on exit, so no model outlives its document.
    module HtmlMathHydrationCache
      CACHE_KEY = :metanorma_html_math_hydration_cache
      MODELS_KEY = Object.new.freeze
      MATH_CLASS_NAMES = [
        "Metanorma::Document::Components::Inline::MathElement",
        "Metanorma::Document::Components::Inline::SemanticMathElement",
        "Metanorma::Document::Components::Inline::RenderedMathElement",
      ].freeze

      class << self
        def with_cache
          install!
          context = Lutaml::Context.current
          previous = context.read(CACHE_KEY)
          context.write(CACHE_KEY, {})
          yield
        ensure
          if previous.nil?
            context.delete(CACHE_KEY)
          else
            context.write(CACHE_KEY, previous)
          end
        end

        def current
          Lutaml::Context.current.read(CACHE_KEY)
        end

        def cacheable_math_class?(klass)
          name = klass.name
          return false unless name

          name.start_with?("Mml::V3::") || MATH_CLASS_NAMES.include?(name)
        end

        def install!
          require "lutaml/xml/leptris/plan_hydrator"
          hydrator = Lutaml::Xml::Leptris::PlanHydrator.singleton_class
          return if hydrator.ancestors.include?(HydratorPatch)

          hydrator.prepend(HydratorPatch)
        end

        # Serialize every hydrated math model whose XML is missing from
        # the opt-in math cache in parallel worker processes. HTML
        # rendering serializes these models with the generic Mml ordered
        # serializer; doing the work here lets a cold build use the
        # available cores instead of serializing one formula at a time.
        def prefetch_serialized_math
          return unless StemMathCache.cache_dir

          models = current&.[](MODELS_KEY)
          return if models.nil? || models.empty?

          by_key = {}
          models.each do |model|
            key = model.instance_variable_get(:@metanorma_math_xml_cache_key)
            next unless key

            cache_key = [
              Components::Inline::MathElement::MATH_XML_CACHE_VERSION, *key,
            ]
            by_key[cache_key] ||= model
          end
          return if by_key.empty?

          serializer = ::Mml::V3::Math.instance_method(:to_xml)
          StemMathCache.prefetch(by_key.keys) do |cache_key|
            serializer.bind_call(by_key[cache_key])
          end
        end
      end

      module HydratorPatch
        def hydrate(model_class, plan, value, **kwargs)
          node = kwargs[:node]
          cache = HtmlMathHydrationCache.current
          unless cache && node && !kwargs[:root] &&
              HtmlMathHydrationCache.cacheable_math_class?(model_class)
            return super
          end

          key = [model_class, kwargs[:register], node.digest, node.prefix]
          cached = cache[key]
          return cached if cached

          result = super
          unless result.nil?
            cache[key] = result
            if MATH_CLASS_NAMES.include?(model_class.name)
              result.instance_variable_set(
                :@metanorma_math_xml_cache_key,
                [model_class.name, kwargs[:register], key[2], node.prefix],
              )
              (cache[MODELS_KEY] ||= []) << result
            end
          end
          result
        end
      end
    end
  end
end
