# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  module Document
    # The attribute names of a lutaml model class that can hold child
    # model objects: its collections and its singular attributes typed as
    # lutaml models. The document layer's tree walks (the AsciiDoc source
    # adapter's normalize passes, the model walkers, the id reservation)
    # run dozens of times over the same CoreModel and AsciiDoc model trees;
    # reading every declared attribute — strings, integers, booleans,
    # dates — through public_send, after a class-level attributes lookup
    # per node, was the largest single share of the compile.
    #
    # Only the built-in scalar types are skipped; a declaration the filter
    # does not recognise (a union, an unresolved type name, a custom type)
    # is walked as before, so a child value can never be dropped from a
    # walk. The name list is cached per class on the Ractor: class
    # declarations are stable for the process, and a worker Ractor never
    # touches main-Ractor state.
    module WalkableAttributes
      CACHE_KEY = :__metanorma_walkable_attributes__
      SCALAR_TYPES = %i[string integer float decimal boolean date datetime
                        date_time time symbol hash array].freeze
      # Parse bookkeeping attributes carried on model nodes; no tree walk
      # treats them as content children.
      NON_CHILD_ATTRIBUTES = %i[element_order metadata_entries
                                element_attributes edges].freeze

      module_function

      def names(klass)
        cache = Ractor.current[CACHE_KEY] ||= {}
        cache[klass] ||= klass.attributes.each_with_object([]) do |(name, definition), out|
          next if NON_CHILD_ATTRIBUTES.include?(name)

          out << name if walkable?(definition)
        end.freeze
      end

      def walkable?(definition)
        return true if definition.union?

        type = definition.unresolved_type
        return false if type.is_a?(Symbol) && SCALAR_TYPES.include?(type)
        return false if type.is_a?(Class) &&
          !(type <= ::Lutaml::Model::Serializable)

        true
      rescue StandardError
        true
      end
    end
  end
end
