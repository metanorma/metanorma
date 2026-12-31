require_relative "../../isodoc"

module Metanorma
  module Standoc
    # A {Converter} implementation that generates HTML output, and a document
    # schema encapsulation of the document for validation
    #
    class PdfConvert < ::IsoDoc::XslfoPdfConvert
      def initialize(options)
        @libdir = File.expand_path("../../isodoc", __dir__)
        super
      end

      def pdf_stylesheet(_docxml)
        "base.standard.xsl"
      end
    end
  end
end
