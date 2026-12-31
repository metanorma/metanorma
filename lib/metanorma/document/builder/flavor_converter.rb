# frozen_string_literal: true

require_relative "../../standoc/converter_registry"

module Metanorma
  module Document
    class Builder
    # The flavor's semantic converter (Metanorma::<Flavor>::Converter) is
    # the context its metadata front end and cleanup passes read: the
    # cleanup processor is instantiated with it, and every pass reads the
    # state its init derived from the document attributes. Ceradoc has no
    # Asciidoctor document to hand it, so the converter is located through
    # Metanorma's own converter registry — which each flavor converter
    # populates from its register_for — and initialized from the attribute
    # surface alone, without the Asciidoctor converter machinery.
    class FlavorConverter
      def self.for(backend, node)
        converter_class = Metanorma::Core::Flavors.converter_for(backend) ||
          Metanorma::Standoc::ConverterRegistry.for(backend) or
          raise ArgumentError,
                "No Metanorma converter is registered for backend " \
                "#{backend.inspect}"
        converter = converter_class.for_model(backend, node)
        converter.init(node)
        converter
      end
    end
    end
  end
end
