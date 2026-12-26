# frozen_string_literal: true

require "asciidoctor"

module Metanorma
  module Document
    class Builder
    # The flavor's semantic converter (Metanorma::<Flavor>::Converter) is
    # the context its metadata front end and cleanup passes read: the
    # cleanup processor is instantiated with it, and every pass reads the
    # state its init derived from the document attributes. Ceradoc has no
    # Asciidoctor document to hand it, so the converter is located by the
    # flavor's registered backend and initialized from the attribute
    # surface alone.
    class FlavorConverter
      def self.for(backend, node)
        converter_class = ::Asciidoctor::Converter.for(backend.to_s) or
          raise ArgumentError,
                "No Metanorma converter is registered for backend #{backend.inspect}"
        converter = converter_class.new(backend, { document: node })
        converter.init(node)
        converter
      end
    end
    end
  end
end
