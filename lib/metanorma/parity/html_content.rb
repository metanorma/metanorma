# frozen_string_literal: true

require "tmpdir"
require "uri"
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
      FOOTNOTE_REFS = "a.FootnoteRef, a.TableFootnoteRef, a.footnote-ref, " \
                      "a.fn-link, a[role='doc-noteref']"
      # Link destinations identified by kind and document-order number.
      NUMBERED = { "figure" => "figure, div.figure", "table" => "table" }.freeze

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
        old, new = clean_bodies(reference, candidate).map do |body|
          content(body)
        end
        old.each_with_object({}) do |(category, entries), diff|
          next if entries == new[category]

          diff[category] = [entries, new[category]]
        end
      end

      private

      def clean_bodies(*html)
        bodies = html.map { |source| Nokogiri::HTML5(source).at_css("body") }
        # The presentation TOC clause keeps its ID in both engines, but the
        # document engine does not mark its in-body heading as a TOC.
        toc_ids = bodies.flat_map { |body| body.css(TOC) }
          .filter_map { |node| node["id"] }
        bodies.map { |body| clean_body(body, toc_ids) }
      end

      def render(engine, path, xml, dir)
        converter = Core::Isodoc.resolve_converter(
          @flavor, presxml: false, html_engine: engine
        )
        output = File.join(dir, "#{engine}.html")
        converter.convert(path, xml.dup, false, output)
        File.read(output, encoding: "UTF-8")
      end

      def clean_body(body, toc_ids)
        remove_toc(body, toc_ids)
        # The sections wrapper repeats the generated document title in an
        # unlabelled paragraph. Authored paragraphs carry their own IDs.
        body.css(".doc-title + div > p:first-child:not([id])").remove
        body.css("style, script, .skip-nav, .doc-header, .doc-footer, " \
                 ".toc-heading, .title-section, .doc-title, .zzSTDTitle1, " \
                 ".footnotes-title, .footnote-backref, .fn-popup").remove
        body.css("br").each { |br| br.replace(" ") }
        body
      end

      def remove_toc(body, toc_ids)
        body.css("[id]").each do |node|
          node.remove if toc_ids.include?(node["id"])
        end
        body.css(TOC).remove
      end

      # Extract captions before their containers so a lost caption is
      # reported once, even when the legacy engine used a paragraph.
      def content(body)
        targets = index_targets(body)
        clean_footnotes(body, targets)
        captions = extract(body, CAPTIONS)
        { xrefs: xrefs(body, targets),
          captions: captions,
          footnotes: footnotes(body, targets),
          headings: extract(body, HEADINGS),
          tables: tables(body),
          figures: figures(body),
          paragraphs: extract(body, "p") }
      end

      def index_targets(body)
        body.css("[id], a[name]").to_h do |node|
          [node["id"] || node["name"], node]
        end
      end

      def text(node)
        node.text.gsub(/[[:space:]]+/, " ").strip
      end

      def extract(body, selector)
        body.css(selector).remove.map { |node| text(node) }.reject(&:empty?)
      end

      def xrefs(body, targets)
        body.css("a[href^='#'], a.xref[href]").reject do |link|
          link.matches?(".anchor, .header, #{FOOTNOTE_REFS}")
        end.map { |link| [text(link), target_text(link, targets)] }
      end

      def target(link, targets)
        href = link["href"].to_s
        return unless href.start_with?("#")

        targets[URI::DEFAULT_PARSER.unescape(href.delete_prefix("#"))]
      end

      def target_text(link, targets)
        node = target(link, targets)
        return ["unresolved", link["href"]] unless node

        return text(node) if node.parent.nil? || node.matches?(FOOTNOTES)

        destination_text(node)
      end

      def destination_text(node)
        # Keep caption and cell changes in their own categories, while
        # distinguishing even two otherwise identical figures or tables by
        # their document-order number.
        NUMBERED.each do |kind, selector|
          next unless node.matches?(selector)

          return [kind, node.document.css(selector).index(node) + 1]
        end

        heading = node.element_children.find do |child|
          child.matches?(HEADINGS)
        end
        text(heading || node)
      end

      def clean_footnotes(body, targets)
        body.css(FOOTNOTES).each do |note|
          note.css(".footnote-label, span.TableFootnoteRef").remove
          note.css("a[href^='#']").each do |link|
            link.remove if footnote_decoration?(link, note, targets)
          end
        end
      end

      def footnote_decoration?(link, note, targets)
        destination = target(link, targets)
        # Legacy notes contain a copy of the marker and an unclassed
        # backlink. Identify these by their destination, not their text.
        destination&.matches?(FOOTNOTE_REFS) ||
          (link.matches?(FOOTNOTE_REFS) && destination == note)
      end

      def footnotes(body, targets)
        notes = remove_footnotes(body)
        links = body.css(FOOTNOTE_REFS)
        referenced = links.filter_map { |link| target(link, targets) }
        # Unreferenced bodies still count: losing a note must be reported.
        links.map { |link| [text(link), target_text(link, targets)] } +
          unreferenced(notes, referenced).map { |note| [nil, text(note)] }
      end

      # Legacy table notes nest a p.TableFootnote in the referenced div, and
      # the document engine wraps its note in an unlabelled div. Remove only
      # the outermost note, so the referenced element keeps its text.
      def remove_footnotes(body)
        body.css(FOOTNOTES).reject { |note| note.ancestors(FOOTNOTES).any? }
          .each(&:unlink)
      end

      def unreferenced(notes, referenced)
        notes.reject do |note|
          referenced.any? do |node|
            node == note || node.ancestors.include?(note)
          end
        end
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
