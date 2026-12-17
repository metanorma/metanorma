# frozen_string_literal: true

require "tmpdir"
require "nokogiri"
require "metanorma"
require "metanorma-standoc"
require "metanorma/core/isodoc"

module Metanorma
  module Parity
    # Compare the content of the two published HTML files in document order.
    class HtmlContent
      TOC = "#toc, .toc, .TOC, .toc-nav, [role='doc-toc']"
      CAPTIONS = "caption, figcaption, .FigureTitle, .TableTitle, " \
                 ".table-caption"
      HEADINGS = "h1, h2, h3, h4, h5, h6, h7, h8, .inline-header"
      FOOTNOTES = ".footnote, .TableFootnote, [role='doc-footnote']"

      def initialize(flavor)
        @flavor = flavor
      end

      def compare(path)
        xml = File.read(path, encoding: "UTF-8")
        Dir.mktmpdir do |dir|
          reference = render(:isodoc, path, xml, dir)
          candidate = render(:document, path, xml, dir)
          differences(reference, candidate)
        end
      end

      def differences(reference, candidate)
        old = content(reference)
        new = content(candidate)
        old.each_with_object({}) do |(category, entries), diff|
          next if entries == new[category]

          diff[category] = [entries, new[category]]
        end
      end

      private

      def render(engine, path, xml, dir)
        converter = Core::Isodoc.resolve_converter(
          @flavor, presxml: false, html_engine: engine
        )
        output = File.join(dir, "#{engine}.html")
        converter.convert(path, xml.dup, false, output)
        File.read(output, encoding: "UTF-8")
      end

      def clean_body(html)
        body = Nokogiri::HTML5(html).at_css("body")
        body.css("style, script, .skip-nav, .doc-header, .doc-footer, " \
                 ".toc-heading, .footnotes-title, .footnote-backref").remove
        body.css("br").each { |br| br.replace(" ") }
        body
      end

      # Extract captions before their containers so a lost caption is
      # reported once, even when the legacy engine used a paragraph.
      def content(html)
        body = clean_body(html)
        { toc: toc_entries(body),
          xrefs: xrefs(body),
          captions: extract(body, CAPTIONS),
          footnotes: extract(body, FOOTNOTES),
          headings: extract(body, HEADINGS),
          tables: tables(body),
          figures: figures(body),
          paragraphs: extract(body, "p") }
      end

      def toc_entries(body)
        body.css(TOC).remove.css("a").map { |link| text(link) }
      end

      def text(node)
        node.text.gsub(/[[:space:]]+/, " ").strip
      end

      def extract(body, selector)
        body.css(selector).remove.map { |node| text(node) }.reject(&:empty?)
      end

      def xrefs(body)
        body.css("a[href^='#'], a.xref[href]").reject do |link|
          link.matches?(".anchor, .header, .FootnoteRef, .TableFootnoteRef, " \
                        ".footnote-ref, [role='doc-noteref']")
        end.map { |link| link["href"] }
      end

      def tables(body)
        body.css("table").remove.map do |table|
          table.css("tr").map do |row|
            row.css("th, td").map { |cell| text(cell) }
          end
        end
      end

      def figures(body)
        body.css("figure, div.figure").remove.map do |figure|
          [text(figure), figure.css("img").map { |img| img["alt"].to_s }]
        end
      end
    end
  end
end
