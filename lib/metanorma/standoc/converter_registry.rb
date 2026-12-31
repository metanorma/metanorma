# frozen_string_literal: true

module Metanorma
  module Standoc
    # Metanorma's own registry of flavor converter classes, keyed by
    # backend name. Flavor converters register here from
    # {Standoc::Converter.register_for}; the model front end looks the
    # flavor converter up through this table instead of Asciidoctor's
    # converter registry, so it does not depend on Asciidoctor being
    # loaded (metanorma/mxg#66).
    #
    # Registration happens at class definition time in the main Ractor;
    # the model front end resolves it there too (the output worker
    # Ractors do not build document models).
    module ConverterRegistry
      module_function

      def register(backend, converter_class)
        classes[backend.to_s] = converter_class
      end

      def for(backend)
        classes[backend.to_s]
      end

      def classes
        @classes ||= {}
      end
    end
  end
end
