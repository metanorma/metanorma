# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  module Document
    class Builder
      # Lutaml's XML plan fast path scans every parsed document against the
      # compiled plan (ComplementScanner) before hydrating. Its Scanner
      # rebuilds the plan's expected namespace-prefix set on every call by
      # walking the whole plan tree; the plan is cached per model class
      # (PlanCompiler's plan cache) and its tree is immutable, so the prefix
      # set is computed once per plan tree. A document with 1,642 formulas
      # builds 1,642 MathML model trees and the repeated walk was ~10% of
      # the compile.
      module LutamlComplementPrefixCache
        CACHE_KEY = :__metanorma_lutaml_expected_prefixes__

        private

        def expected_prefixes(tree)
          cache = Ractor.current[CACHE_KEY] ||= {}.compare_by_identity
          return cache[tree] if cache.key?(tree)

          cache[tree] = super
        end
      end
    end
  end
end

begin
  require "lutaml/xml/leptris/complement_scanner"
  ::Lutaml::Xml::Leptris::ComplementScanner::Scanner.prepend(
    Metanorma::Document::Builder::LutamlComplementPrefixCache,
  )
rescue LoadError, NameError
  # a lutaml vintage without the leptris plan lane keeps its own scanner
end
