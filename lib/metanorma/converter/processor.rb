require_relative "../processor"

module Metanorma
  module Standoc
    class Processor < Metanorma::Processor
      class << self
        attr_reader :asciidoctor_backend
      end

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :standoc
        @input_format = :asciidoc
        @asciidoctor_backend = :standoc
      end

      def output_formats
        super.merge(
          html: "html",
          # :doc is another name for :docx; the file written is .docx.
          doc: "docx",
          pdf: "pdf",
        )
      end

      def version
        "Metanorma::Standoc #{Metanorma::Standoc::VERSION}/" \
          "IsoDoc #{IsoDoc::VERSION}"
      end

      def output(isodoc_node, inname, outname, format, options = {})
        options_preprocess(options)
        case format
        when :html
          fonts = { body: options[:bodyfont], header: options[:headerfont],
                    monospace: options[:monospacefont] }.compact
          Metanorma::Core::Isodoc.create(
            :standoc, presxml: false, html_engine: :document,
                      lang: options[:language] || "en",
                      script: options[:script] || "Latn",
                      fonts: fonts.empty? ? nil : fonts
          ).convert(inname, isodoc_node, nil, outname)
        when :doc, :docx
          require_relative "../docx"
          Metanorma::Docx::Converter.new(options)
            .convert(inname, isodoc_node, nil, outname)
        when :pdf
          IsoDoc::Standoc::PdfConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        when :presentation
          IsoDoc::PresentationXMLConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        else
          super
        end
      end
    end
  end
end
