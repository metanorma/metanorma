require_relative "base_convert"
require_relative "../../isodoc"

module Metanorma
  module Generic
    class PdfConvert < ::IsoDoc::XslfoPdfConvert
      def initialize(options)
        @libdir = File.expand_path("../../isodoc/generic", __dir__)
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
