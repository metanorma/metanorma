require_relative "init"
require_relative "metadata"
require_relative "../presentation"

module Metanorma
  module Generic
    class PresentationXMLConvert < ::Metanorma::Presentation::XMLConvert
      def annex_delim(_elem)
        "<br/>"
      end

      include Init
    end
  end
end
