# frozen_string_literal: true

module Metanorma
  module Document
    # Converts a Metanorma typed document model to AsciiDoc by mapping it
    # onto the ceradoc CoreModel hub and delegating to ceradoc's AsciiDoc
    # serializer.
    #
    # ceradoc is loaded lazily by Writer#to_adoc; requiring this namespace
    # does not load it.
    module Adoc
      autoload :Bibliography, "metanorma/document/adoc/bibliography"
      autoload :BibliographySerializerCompat,
               "metanorma/document/adoc/bibliography_serializer_compat"
      autoload :Blocks, "metanorma/document/adoc/blocks"
      autoload :Fields, "metanorma/document/adoc/fields"
      autoload :Header, "metanorma/document/adoc/header"
      autoload :Inlines, "metanorma/document/adoc/inlines"
      autoload :Lists, "metanorma/document/adoc/lists"
      autoload :Registry, "metanorma/document/adoc/registry"
      autoload :Sections, "metanorma/document/adoc/sections"
      autoload :Tables, "metanorma/document/adoc/tables"
      autoload :Writer, "metanorma/document/adoc/writer"

      module_function

      # Render a Metanorma typed document model as AsciiDoc.
      #
      # @param root_model [Metanorma::Document::Root, Lutaml::Model::Serializable]
      #   a flavor Root model parsed from semantic XML
      # @param options [Hash] :flavor_attributes is a callable taking the
      #   bibdata model and returning a hash of extra document attributes
      #   (the hook flavor mappings plug into); no flavor mappings ship here
      # @return [String] AsciiDoc text
      def to_adoc(root_model, **)
        Writer.new(root_model, **).to_adoc
      end
    end
  end
end
