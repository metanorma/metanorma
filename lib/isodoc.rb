require_relative "isodoc/version"

require "moxml"
require "uuidtools"
require "base64"
require "image_size"
require "liquid"
require "htmlentities"
require "relaton/render"

require_relative "metanorma/presentation"
require_relative "isodoc/xslfo_convert"
require_relative "metanorma/i18n"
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
