# frozen_string_literal: true

require "base64"
require "tmpdir"
require "moxml"

# The %{name} placeholders are PageFurniture's, not format strings.
# rubocop:disable-next Style/FormatStringToken
module Metanorma
  module Generic
    # Word output of the generic flavour: Metanorma::Docx, with the header,
    # footer and logo of the legacy .doc. They are worded here as the
    # generic Word template had them; a header or cover page that a flavour
    # configures, or a document names, is read from that template.
    class DocxConverter < Metanorma::Docx::Converter
      RIGHTS = "© %{publisher}%[ %{year}] – All rights reserved"
      RUNNING = "%[%{agency} ]%{identifier}%[:%{year}]"
      DOCX_PAGE = {
        header: "\t#{RUNNING}",
        even_header: RUNNING,
        footer: "#{RIGHTS}\t%{page}",
        even_footer: "%{page}\t#{RIGHTS}",
        cover_header: RIGHTS,
      }.freeze

      # the page slots, by the part ids of the generic header template
      PARTS = { header: "h2", even_header: "eh2", footer: "f2",
                even_footer: "ef2", cover_header: "h1" }.freeze

      # A PAGE field of Word HTML, with the number Word last showed in it
      CONDITIONAL_PAGE_FIELD =
        /<!--\[if\ supportFields\]>(?:(?!<!\[endif\]).)*?PAGE.*?field-end
         .*?<!\[endif\]-->/mx
      PAGE_FIELD = /<span[^>]*field-begin[^>]*><\/span>\s*PAGE
                    .*?field-end[^>]*><\/span>/mx
      WORD_TAB = /<span[^>]*mso-tab-count:\s*\d+[^>]*>.*?<\/span>/m

      # @param configuration [Metanorma::Generic::Configuration]
      # @param options [Hash] :header and :wordcoverpage, a document's own
      def initialize(configuration, options = {})
        super(DOCX_PAGE)
        @header = options[:header] || configuration&.header
        @cover_page = options[:wordcoverpage] || configuration&.wordcoverpage
      end

      private

      def with_page_options(input_filename, file)
        folder = File.dirname(File.absolute_path(input_filename))
        header = template(@header, folder)
        cover = template(@cover_page, folder)
        return yield @page_options unless header || cover

        Dir.mktmpdir do |dir|
          xml = file || File.read(input_filename, encoding: "utf-8")
          metadata = metadata(xml.to_s, input_filename, dir)
          yield template_options(header, cover, metadata, dir)
        end
      end

      def template_options(header, cover, metadata, dir)
        options = @page_options.dup
        header and options.merge!(header_options(render(header, metadata)))
        cover and options.merge!(logo_options(cover, metadata, dir))
        options
      end

      # A template path, from the document's folder or the working one
      def template(path, folder)
        return if path.nil? || path.empty?

        local = File.expand_path(path, folder)
        File.exist?(local) ? local : path
      end

      # The values the legacy converter gave its Liquid templates
      def metadata(xml, input_filename, workdir)
        require "metanorma/generic/init"
        host = Metanorma::Generic::XrefHost
          .new(language: "en", script: "Latn", workdir: workdir)
        docxml, = host.convert_init(xml, input_filename, false)
        host.info(docxml, nil)
        host.meta.get.merge(labels: host.meta.labels).stringify_all_keys
      end

      def render(path, metadata)
        Metanorma::Presentation::Common.liquid(File.read(path, encoding: "utf-8"))
          .render(metadata)
      end

      def header_options(html)
        parts = Moxml.new.parse_html(word_fields(html))
        options = PARTS.to_h { |slot, id| [slot, part_lines(parts, id)] }
        # even pages of their own only when the template words them
        %i[even_header even_footer].each do |slot|
          options[slot] = nil if options[slot].empty?
        end
        options
      end

      def word_fields(html)
        html.gsub(CONDITIONAL_PAGE_FIELD, "%{page}")
          .gsub(PAGE_FIELD, "%{page}")
          .gsub(WORD_TAB, "\t")
      end

      def part_lines(parts, id)
        parts.xpath("//div[@id = '#{id}']//p")
          .map { |p| aligned_line(p) }.reject(&:empty?)
      end

      # A tab moves to the right margin; with two, the first to the centre
      def aligned_line(paragraph)
        text = paragraph.text.gsub(/[[:space:]&&[^\t]]+/, " ")
          .gsub(/ ?\t ?/, "\t").gsub(/\A | \z/, "")
        return text if text.empty? || text.include?("\t")

        case alignment(paragraph)
        when "right" then "\t#{text}"
        when "center" then "\t#{text}\t"
        else text
        end
      end

      def alignment(paragraph)
        paragraph["style"].to_s[/text-align:\s*(\w+)/, 1] || paragraph["align"]
      end

      # The logo the configured cover page shows, if it shows one
      def logo_options(cover, metadata, dir)
        html = render(cover, metadata)
        image = Moxml.new.parse_html(html).at_xpath("//img[@src != '']") or
          return {}
        path = image_file(image["src"], File.dirname(cover), dir) or return {}
        width = image["width"].to_i
        { logo: path, logo_width: (width * 0.75 if width.positive?),
          logo_position: logo_position(html, metadata["doctitle"].to_s) }
      end

      def logo_position(html, title)
        at = title.empty? ? nil : html.index(title)
        at && html.index("<img") > at ? :bottom : :top
      end

      def image_file(source, folder, dir)
        data = %r{\Adata:image/(\w+)[^,]*;base64,}.match(source)
        return decoded_image(data, dir) if data

        path = File.expand_path(source, folder)
        path if File.file?(path)
      end

      def decoded_image(data, dir)
        path = File.join(dir, "cover-logo.#{data[1]}")
        File.binwrite(path, Base64.decode64(data.post_match))
        path
      end
    end
  end
end
