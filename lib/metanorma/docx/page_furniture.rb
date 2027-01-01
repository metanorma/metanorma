# frozen_string_literal: true

require "fileutils"
require "tmpdir"

# The %{name} placeholders are this class's own, not format strings.
# rubocop:disable-next Style/FormatStringToken
module Metanorma
  module Docx
    # Page header, footer, page numbers, sections and cover logo of one
    # conversion. The caller of Metanorma::Docx.convert words them:
    #
    #   header, footer           running lines
    #   even_header, even_footer for even pages; either one turns on
    #                            different odd and even pages
    #   cover_header,            first page only, which otherwise has
    #   cover_footer             neither
    #   closing_footer           a last page holding only this footer
    #   logo, logo_width         image file and its width in points,
    #   logo_position            drawn at the :top or :bottom of the cover
    #   front_matter_numbering   page number format ahead of the body,
    #                            which then starts a page numbered 1;
    #                            nil numbers straight through
    #
    # A text is a line or an array of lines. A tab moves to the right
    # margin; with two, the first moves to the centre. %{page} is the
    # page number; %{identifier}, %{year}, %{holder}, %{publisher},
    # %{agency}, %{title} and %{edition} come from the bibdata
    # (PageFields). A part in %[ ] is dropped when a value in it is
    # missing. "" writes nothing.
    class PageFurniture
      DEFAULT_HEADER = "\t%{identifier}"
      DEFAULT_FOOTER = "%[© %{holder} %{year}]\t%{page}"

      OPTIONS = {
        header: nil, footer: nil, even_header: nil, even_footer: nil,
        cover_header: nil, cover_footer: nil, closing_footer: nil,
        logo: nil, logo_width: nil, logo_position: :top,
        front_matter_numbering: "lowerRoman"
      }.freeze

      PLACEHOLDER = /%\{(\w+)\}/
      OPTIONAL = /%\[(.*?)\]/
      PAGE = "%{page}"

      EMU_PER_POINT = 12_700
      EMU_PER_PIXEL = 9525
      EMU_PER_TWIP = 635

      def initialize(resolver, **options)
        unknown = options.keys - OPTIONS.keys
        unless unknown.empty?
          raise ArgumentError, "unknown keywords: #{unknown.join(', ')}"
        end

        @resolver = resolver
        @options = OPTIONS.merge(options)
        @values = {}
        @front_closed = false
      end

      # Take the values of the placeholders from the document's <bibdata>
      # (prepared document, <bibdata> element, or XML); empty values
      # when it has none.
      def read(source)
        @values = PageFields.new(source).to_h
      end

      # Draw the logo when +position+ is where the caller wants it; nil
      # when not drawn.
      def draw_logo(doc, position)
        logo = @options[:logo]
        return unless logo && position == @options[:logo_position]

        para = Uniword::Builder::ParagraphBuilder.new
        para << logo_run(doc, logo)
        doc << para
      end

      # End the front matter with a section break when it is numbered
      # apart from the body; false otherwise.
      def end_front_matter(doc)
        return false unless @options[:front_matter_numbering]

        doc.section_break { |section| front(section) }
        @front_closed = true
      end

      # Only the last member ends with body-level section properties.
      # All earlier members end with a next-page section break.
      def finish(doc, last: true)
        if closing_footer
          doc.section_break { |section| current(section) }
          doc << Uniword::Builder::ParagraphBuilder.new
        end
        finish_section(doc, last) do |section|
          closing_footer ? closing(section) : current(section)
        end
      end

      private

      def closing_footer
        @options[:closing_footer]
      end

      def finish_section(doc, last, &)
        return doc.section_break(&) unless last

        section = Uniword::Builder::SectionBuilder.new(document: doc.model)
        yield section
        doc.model.body.section_properties = section.build
      end

      def current(section)
        @front_closed ? body(section) : front(section)
      end

      # The first section: the cover, and all that precedes the body.
      def front(section)
        page(section)
        number(section, @options[:front_matter_numbering])
        furnish(section, "default", header, footer)
        furnish(section, "first", @options[:cover_header],
                @options[:cover_footer])
        even(section) if even?
      end

      def even(section)
        furnish(section, "even", @options[:even_header] || header,
                @options[:even_footer] || footer)
      end

      # The body inherits the running header and footer of the front.
      def body(section)
        page(section)
        number(section, "decimal", start: 1)
      end

      def closing(section)
        page(section)
        furnish(section, "default", nil, closing_footer)
        furnish(section, "even", nil, closing_footer) if even?
      end

      def header
        @options[:header] || DEFAULT_HEADER
      end

      def footer
        @options[:footer] || DEFAULT_FOOTER
      end

      def even?
        !!(@options[:even_header] || @options[:even_footer])
      end

      def page(section)
        section.page_size(width: Adapter::PAGE_WIDTH,
                          height: Adapter::PAGE_HEIGHT)
        section.margins(**Adapter::PAGE_MARGINS)
      end

      def number(section, format, start: nil)
        return unless format

        section.model.page_numbering =
          Uniword::Wordprocessingml::PageNumbering.new(fmt: format,
                                                       start: start)
      end

      # A part is written even when empty: a section without one repeats
      # that of the section before.
      def furnish(section, type, header_text, footer_text)
        section.header(type: type) do |part|
          paragraphs(header_text, :page_header).each { |p| part << p }
        end
        section.footer(type: type) do |part|
          paragraphs(footer_text, :page_footer).each { |p| part << p }
        end
      end

      def paragraphs(text, style_key)
        lines = Array(text).map { |line| fill(line) }
          .reject { |line| line.strip.empty? }
        return [Uniword::Builder::ParagraphBuilder.new] if lines.empty?

        lines.map { |line| paragraph(line, style_key) }
      end

      def fill(line)
        kept = line.gsub(OPTIONAL) do
          part = Regexp.last_match(1)
          names = part.scan(PLACEHOLDER).flatten
          names.any? { |name| value(name).empty? } ? "" : part
        end
        kept.gsub(PLACEHOLDER) { value(Regexp.last_match(1)) }
      end

      def value(name)
        name == "page" ? PAGE : @values.fetch(name.to_sym).to_s
      end

      def paragraph(line, style_key)
        para = styled_paragraph(style_key)
        count = line.count("\t") + 1
        line.split("\t").each_with_index do |segment, index|
          para << tab(index, count) if index.positive?
          runs(segment).each { |run| para << run }
        end
        para
      end

      def styled_paragraph(style_key)
        para = Uniword::Builder::ParagraphBuilder.new
        style = @resolver.paragraph_style(style_key)
        para.style = style if style
        para
      end

      def tab(index, count)
        alignment = index == count - 1 ? "right" : "center"
        Uniword::Wordprocessingml::Run.new(
          position_tab: Uniword::Wordprocessingml::PositionTab.new(
            relative_to: "margin", alignment: alignment, leader: "none",
          ),
        )
      end

      def runs(segment)
        segment.split(/(#{Regexp.escape(PAGE)})/o).reject(&:empty?)
          .flat_map do |piece|
            next page_field if piece == PAGE

            Uniword::Wordprocessingml::Run.new(text: piece)
          end
      end

      # A PAGE complex field: begin, instruction, separate, end.
      def page_field
        instruction = Uniword::Wordprocessingml::Run.new(
          instr_text: Uniword::Wordprocessingml::InstrText.new(text: " PAGE "),
        )
        [field_char("begin"), instruction, field_char("separate"),
         field_char("end")]
      end

      def field_char(type)
        Uniword::Wordprocessingml::Run.new(
          field_char: Uniword::Wordprocessingml::FieldChar.new(
            fldCharType: type,
          ),
        )
      end

      # The image is read under a name of its own: a figure of the
      # document with the same file name would share its part.
      def logo_run(doc, logo)
        width, height = logo_size(logo)
        Dir.mktmpdir do |dir|
          copy = File.join(dir, "docx-cover-logo#{File.extname(logo)}")
          FileUtils.cp(logo, copy)
          Uniword::Builder::ImageBuilder.create_run(
            doc, copy, width: width, height: height, alt_text: "Logo"
          )
        end
      end

      def logo_size(logo)
        pixels_wide, pixels_high =
          Uniword::Builder::ImageBuilder.read_dimensions(logo)
        points = @options[:logo_width]
        width = if points
                  points * EMU_PER_POINT
                else
                  [pixels_wide * EMU_PER_PIXEL,
                   Adapter::TEXT_WIDTH * EMU_PER_TWIP].min
                end
        [width.round, (width * pixels_high.fdiv(pixels_wide)).round]
      end
    end
  end
end
