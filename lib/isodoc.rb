require_relative "isodoc/version"

require "moxml"
require "uuidtools"
require "base64"
require "image_size"
require "html2doc"
require "liquid"
require "htmlentities"
require "relaton/render"

require_relative "isodoc/source_highlighter"
require_relative "isodoc/common"
require_relative "isodoc/asset_store"
require_relative "isodoc/convert"
require_relative "isodoc/metadata"
require_relative "isodoc/word_convert"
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
    # worker Ractors; called from the main Ractor's seal step.
    def publish_ractor_state!
      Metanorma::Core::RactorPublication.publish_constants!(self,
                                                             tolerant: true)
    end
  end
end
