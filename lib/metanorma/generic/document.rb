# frozen_string_literal: true

require_relative "../document"
require_relative "../standoc/document"
module Metanorma
  module Generic
  end
end

module Metanorma
  module Generic::Document
    autoload :Root, "metanorma/generic/document/root"

    # The flavor-table HTML renderer entry for generic. Defined on the
    # module (a shareable self) so the Proc can be made shareable for
    # non-main Ractors.
    def self.html_renderer
      lambda do |_document, **_options|
        Metanorma::Html::StandardRenderer
      end
    end
  end
end

module Metanorma
  existing = defined?(Metanorma::GenericDocument) && Metanorma::GenericDocument
  if !existing.equal?(Metanorma::Generic::Document)
    Metanorma.send(:remove_const, :GenericDocument) if existing
    GenericDocument = Metanorma::Generic::Document
  end
end

# OCP adoption: ONE registration in the metanorma-core flavor table. The
# flavor table only: the model front end requires the document namespace
# without loading the rest of the core (which loads Asciidoctor).
require_relative "../core/flavor"
require_relative "../core/flavor_registry"
require_relative "../core/flavors"

Metanorma::Core::Flavors.register(Metanorma::Core::Flavor.new(
  name: :generic,
  gem: "metanorma-generic",
  model_root: Metanorma::Generic::Document::Root,
  pubid_module: nil,
  renderers: { html: Metanorma::Generic::Document.html_renderer },
))
