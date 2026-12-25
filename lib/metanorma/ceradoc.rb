# frozen_string_literal: true

require "ceradoc"
require "metanorma/document"
require "metanorma/standoc/document"

module Metanorma
  # The Ceradoc → Metanorma document-model bridge: builds the typed
  # Metanorma document model directly from Ceradoc's CoreModel.
  module Ceradoc
    CORE = ::Ceradoc::CoreModel

    # A source construct the bridge has no document-model counterpart for.
    class UnsupportedNode < ArgumentError; end

    autoload :AsciiDocInput, "metanorma/ceradoc/asciidoc_input"
    autoload :AttributeNode, "metanorma/ceradoc/attribute_node"
    autoload :Bibdata, "metanorma/ceradoc/bibdata"
    autoload :BibitemResolver, "metanorma/ceradoc/bibitem_resolver"
    autoload :Builder, "metanorma/ceradoc/builder"
    autoload :IsoBuilder, "metanorma/ceradoc/iso_builder"
    autoload :SemanticConverter, "metanorma/ceradoc/semantic_converter"
    autoload :SemanticLayout, "metanorma/ceradoc/semantic_layout"
    autoload :SemanticXml, "metanorma/ceradoc/semantic_xml"
    autoload :Source, "metanorma/ceradoc/source"

    # The flavor's model root, or the shared Standoc root when the flavor
    # table has no model for the type.
    def self.root_class_for(type)
      flavor = type && Metanorma::Core::Flavors.resolve(type.to_sym)
      flavor&.model_root_class || Metanorma::Standoc::Document::Root
    end
  end
end
