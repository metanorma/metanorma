require_relative "isodoc/version"

require "moxml"
require "uuidtools"
require "base64"
require "image_size"
require "liquid"
require "htmlentities"
require "relaton/render"

require_relative "isodoc/source_highlighter"
require_relative "isodoc/common"
require_relative "isodoc/asset_store"
require_relative "isodoc/convert"
require_relative "isodoc/metadata"
require_relative "isodoc/xslfo_convert"
require_relative "isodoc/presentation_xml_convert"
require_relative "isodoc/xref"
require_relative "isodoc/i18n"
require_relative "isodoc/css_border_parser"
require_relative "metanorma/output"
require_relative "relaton/render-isodoc/general"

module IsoDoc
  class << self
    # Publish this namespace's own constants as shareable data for
    # worker Ractors; called from the main Ractor's seal step. Autoloads
    # under IsoDoc belong to the flavor gems (isodoc/<flavor>/...): the
    # flavors a worker compiles are resolved by RactorSeal.seal_flavors!,
    # so this core walk must not load an unrelated flavor's load path.
    def publish_ractor_state!
      Metanorma::Core::RactorPublication.publish_constants!(
        self, tolerant: true, resolve_autoloads: false
      )
    end
  end
end
