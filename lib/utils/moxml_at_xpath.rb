# frozen_string_literal: true

require "moxml"

begin
  require "moxml/adapter/leptris"
rescue LoadError
  # moxml's leptris adapter is absent: nothing to patch
end

if defined?(::Moxml::Adapter::Leptris) &&
    ::Moxml::Adapter::Leptris.respond_to?(:at_xpath) &&
    ::Moxml::Adapter::Leptris.respond_to?(:native_xpath, true)
  module Metanorma
    module Utils
      # Moxml's Leptris adapter treats a nil native first-match result as an
      # unsupported query and re-evaluates the expression on the Ruby XPath
      # engine. A namespace-bound first-only query returns nil when nothing
      # matches as well as when a gate sends it to the Ruby engine, so an
      # absent optional element (a bibdata subdoctype, a presentation
      # metadata flag) walked the whole document in the interpreter — a
      # second each on the PDF Reference's semantic XML. Retry through the
      # nodeset query: the native engine answers an empty result for that
      # form too, and an expression it cannot evaluate still reaches the
      # Ruby engine through the same call. The first-only result and the
      # nodeset first row carry the same native node or scalar.
      module MoxmlAtXpathNative
        def at_xpath(node, expression, namespaces = {}, context: nil)
          namespaces = normalize_xpath_namespaces(namespaces)
          native = native_xpath(node, expression, namespaces,
                                first_only: true, context: context)
          return native unless native.nil?

          result = xpath(node, expression, namespaces, context: context)
          case result
          when ::Moxml::LazyBulkRows, ::Moxml::NodeSet, Array
            result[0]
          else
            result
          end
        end
      end
    end
  end

  ::Moxml::Adapter::Leptris.singleton_class.prepend(
    Metanorma::Utils::MoxmlAtXpathNative,
  )
end
