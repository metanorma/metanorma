require_relative "base_convert"
require_relative "init"
require_relative "../output/xslfo_convert"

module Metanorma
  module Generic
    class PdfConvert < ::Metanorma::Output::XslfoConvert
      def initialize(options)
        @libdir = File.expand_path("../output", __dir__)
        super
      end

      def pdf_stylesheet(_docxml)
        configuration.pdf_stylesheet
      end

      include BaseConvert
      include Init
    end
  end
end
