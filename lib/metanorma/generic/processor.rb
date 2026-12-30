require_relative "../processor"
require_relative "../document"

module Metanorma
  module Generic
    class Processor < Metanorma::Processor
      def configuration
        Metanorma::Generic.configuration
      end

      def initialize # rubocop:disable Lint/MissingSuper
        n = configuration&.metanorma_name&.to_sym
        @short = n || :generic
        @input_format = :asciidoc
        @asciidoctor_backend = n || :generic
      end

      def output_formats
        word_formats(configuration.formats)
      end

      def fonts_manifest
        configuration&.fonts_manifest
      end

      def version
        "Metanorma::Generic #{Metanorma::Generic::VERSION}"
      end

      def extract_options(file)
        head = file.sub(/\n\n.*$/m, "\n")
        ret = %w(htmlstylesheet htmlcoverpage htmlintropage scripts scripts-pdf
                 wordstylesheet standardstylesheet header wordcoverpage
                 wordintropage datauriimage htmltoclevels doctoclevels
                 ulstyle olstyle htmlstylesheet-override sectionsplit
                 wordstylesheet-override).each_with_object({}) do |w, acc|
          m = /\n:#{w}: ([^\n]+)\n/.match(head) or next
          acc[w.sub("-", "_").to_sym] = m[1]
        end
        super.merge(ret)
      end

      def output(isodoc_node, inname, outname, format, options = {})
        options_preprocess(options)
        case format
        when :html
          fonts = { body: options[:bodyfont], header: options[:headerfont],
                    monospace: options[:monospacefont] }.compact
          Metanorma::Core::Isodoc.create(
            :generic, presxml: false, html_engine: :document,
                  lang: options[:language] || "en",
                  script: options[:script] || "Latn",
                  fonts: fonts.empty? ? nil : fonts,
                  **Metanorma::Core::HtmlSiteChrome.for_path(
                    options[:htmlsitechrome]
                  )
          ).convert(inname, isodoc_node, nil, outname)
        when :doc, :docx
          docx_converter(options).convert(inname, isodoc_node, nil, outname)
        when :presentation
          IsoDoc::Generic::PresentationXMLConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        when :pdf
          IsoDoc::Generic::PdfConvert.new(options)
            .convert(inname, isodoc_node, nil, outname)
        else super
        end
      end

      # +options+ name the header and cover page of a document
      def docx_converter(options = {})
        require_relative "docx_converter"
        DocxConverter.new(configuration, options)
      end

      private

      # :doc is another name for :docx, and writes a .docx file. A flavour
      # that subclasses this declares its own formats, so :docx is added
      # here for the generic flavour only.
      def word_formats(formats)
        formats[:doc] or return formats

        word = formats.merge(doc: "docx")
        word[:docx] = "docx" if instance_of?(Processor)
        word
      end
    end
  end
end
