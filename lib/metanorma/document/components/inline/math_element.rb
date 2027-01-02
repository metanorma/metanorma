# frozen_string_literal: true

require "mml"

module Metanorma
  module Document
    module Components
      module Inline
        # A MathML `<math>` element. Modeled via the mml gem's
        # `Mml::V3::Math`, which carries the MathML namespace and a full
        # MathML content model — no raw markup strings (project rule),
        # and the `xmlns` survives round-trips (previously the
        # raw-capture mapping dropped it, silently moving `<math>` into
        # the standoc namespace on serialize).
        #
        # Subclasses SemanticMathElement/RenderedMathElement stay as pure
        # markers so consumers can distinguish the canonical form from
        # the locale-rendered form via `is_a?`.
        class MathElement < Mml::V3::Math
          MATH_XML_CACHE_VERSION = "rendered-math-xml-v1"

          # HTML rendering serializes the same MathML model with the
          # generic Mml serializer, whose ordered walk is expensive on
          # large formulas. When a model was hydrated from a source node
          # and the opt-in math cache directory is set, persist its
          # serialized XML across builds. Models built in memory (the
          # semantic document builder) and calls with serializer options
          # keep the direct path.
          def to_xml(*args, **kwargs)
            key = @metanorma_math_xml_cache_key
            if key && args.empty? && kwargs.empty? &&
                Metanorma::Document::StemMathCache.cache_dir
              return Metanorma::Document::StemMathCache.fetch(
                [MATH_XML_CACHE_VERSION, *key],
              ) { super }
            end
            super
          end
        end
      end
    end
  end
end
