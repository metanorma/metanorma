require "moxml"
require "uuidtools"
require "base64"
require "image_size"
require "liquid"
require "htmlentities"
require "relaton/render"

require_relative "presentation"
require_relative "i18n"
require_relative "output/base"
require_relative "output/xslfo"
require_relative "output/xslfo_convert"

module Metanorma
  module Output
    class << self
      # Publish this namespace's own constants as shareable data for
      # worker Ractors; called from the main Ractor's seal step.
      def publish_ractor_state!
        Metanorma::Core::RactorPublication.publish_constants!(self,
                                                               tolerant: true)
      end
    end
  end
end
