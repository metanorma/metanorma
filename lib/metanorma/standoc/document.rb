# frozen_string_literal: true

# Forward-declare parent namespace so this file is safe to require
# directly (without first requiring metanorma/standoc.rb). Re-opening
# an existing module is idempotent.
module Metanorma
  module Standoc
  end
end

module Metanorma
  module Standoc::Document
    autoload :AnnotationContainer,
             "metanorma/standoc/document/annotation_container"
    autoload :BlockAttributes, "metanorma/standoc/document/block_attributes"
    autoload :BlockXmlMapping, "metanorma/standoc/document/block_attributes"
    autoload :SectionXmlMapping, "metanorma/standoc/document/block_attributes"
    autoload :PresentationAttributes,
             "metanorma/standoc/document/block_attributes"
    autoload :OrderedContent, "metanorma/standoc/document/block_attributes"
    autoload :Blocks, "metanorma/standoc/document/blocks"
    autoload :Boilerplate, "metanorma/standoc/document/boilerplate"
    autoload :Elements, "metanorma/standoc/document/elements"
    autoload :Lists, "metanorma/standoc/document/lists"
    autoload :Metadata, "metanorma/standoc/document/metadata"
    autoload :Namespace, "metanorma/standoc/document/namespace"
    autoload :Refs, "metanorma/standoc/document/refs"
    autoload :Root, "metanorma/standoc/document/root"
    autoload :RootAttributes, "metanorma/standoc/document/root_attributes"
    autoload :RootXmlMapping, "metanorma/standoc/document/root_attributes"
    autoload :Sections, "metanorma/standoc/document/sections"
    autoload :StandardDocumentType,
             "metanorma/standoc/document/standard_document_type"
    autoload :Terms, "metanorma/standoc/document/terms"

    # The flavor-table HTML renderer entry for standoc. Defined on the
    # module (a shareable self) so the Proc can be made shareable for
    # non-main Ractors.
    def self.html_renderer
      lambda do |_document, **_options|
        require_relative "../html"
        Metanorma::Html::StandardRenderer
      end
    end
  end
end
# The flavor table only: the model front end requires this document
# namespace without loading the rest of the core (which loads
# Asciidoctor for the legacy converter path).
require_relative "../core/flavor"
require_relative "../core/flavor_registry"
require_relative "../core/flavors"

# The standoc flavor itself: bare standoc documents (mn-document-class:
# standoc) parse via the concrete Root above and render via the standard
# renderer.
if defined?(Metanorma::Core::Flavors)
  Metanorma::Core::Flavors.register(Metanorma::Core::Flavor.new(
                                      name: :standoc,
                                      gem: "metanorma-standoc",
                                      model_root: Metanorma::Standoc::Document::Root,
                                      pubid_module: nil,
                                      renderers: { html: Metanorma::Standoc::Document
                                        .html_renderer },
                                    ))
end
