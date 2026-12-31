require_relative "../output/xslfo_convert"

module Metanorma
  module Standoc
    # A {Converter} implementation that generates HTML output, and a document
    # schema encapsulation of the document for validation
    #
    class PdfConvert < ::Metanorma::Output::XslfoConvert
      def initialize(options)
        @libdir = File.expand_path("../output", __dir__)
        super
      end

      def pdf_stylesheet(_docxml)
        "base.standard.xsl"
      end
    end
  end
end
