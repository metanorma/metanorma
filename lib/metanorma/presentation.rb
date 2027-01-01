# frozen_string_literal: true

module Metanorma
  module Presentation
    autoload :LazyBibdata, "#{__dir__}/presentation/lazy_bibdata"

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

require_relative "../relaton/render-isodoc/general"

require_relative "i18n"
require_relative "presentation/source_highlighter"
require_relative "presentation/common"
require_relative "presentation/asset_store"
require_relative "presentation/convert"
require_relative "presentation/metadata"
require_relative "presentation/xml_convert"
require_relative "presentation/xref"
require_relative "presentation/css_border_parser"
