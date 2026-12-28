#!/usr/bin/env ruby
# frozen_string_literal: true

# Per-type content check of a DOCX against the presentation XML it was made
# from (metanorma/metanorma#1930).
#
# The question asked is "what content of the presentation XML is absent from
# the DOCX, and is the block order kept?". It counts, per type, in both files:
#
#   headings     section titles (fmt-title of a clause, annex, foreword ...)
#                vs paragraphs with a heading style or an outline level
#   paragraphs   <p> outside tables and footnotes that are not only
#                images, each term (<dt>) of a definition list outside a
#                formula or figure key, each rendered bibliography entry
#                (<bibitem>), each <sourcecode> and each rendered term
#                source (<fmt-termsource>), vs body <w:p> that are
#                not headings, captions, TOC entries, figures or display
#                formulas (a paragraph found only in a header or footer
#                counts as found)
#   tables       <table> vs <w:tbl> (outermost only)
#   table_rows   <tr> vs <w:tr>
#   table_cells  <td>/<th> vs <w:tc> (a vertically merged continuation cell
#                is not a cell)
#   figures      <figure> with a picture and without subfigures, and <p>
#                that hold only images, vs body paragraphs that hold only
#                pictures (a picture with text around it is an inline image
#                of a paragraph; a figure without a picture, such as
#                pseudocode, is its paragraphs)
#   images       outermost <image> vs <w:drawing> / VML <v:imagedata> (what
#                an inline <svg> holds is not counted)
#   footnotes    <fmt-fn-body> outside tables and figures vs footnotes.xml +
#                endnotes.xml (a figure's footnote is in its key: its
#                paragraphs count as paragraphs)
#   formulas     <formula> vs paragraphs with display math (<m:oMathPara>)
#   math         <fmt-stem> vs <m:oMath>
#
# Headings, paragraphs, tables, figures and formulas also form a block
# sequence on each side; the two sequences are aligned (LCS) to name the
# blocks the DOCX lost and the blocks it moved. Paragraphs and headings are
# matched on a digest of their letters and digits, tables on the digest of
# their cell text and figures on the digest of their caption (in the DOCX
# the first caption after the picture, or the caption just before it),
# formulas on the digest of their math text (MathML token text vs m:t
# text; none when empty or repeated in the document); a block whose text
# changed is matched in place when enough of its words
# (word digests) or its math and image counts agree, a table, figure or
# formula by its type alone.
# Digests never leave the process.
#
# Reference documents are private: the output carries counts and element
# ids only, never document text.
#
# Usage:
#   bundle exec ruby script/docx_content_check.rb DOC.presentation.xml DOC.docx
#   bundle exec ruby script/docx_content_check.rb --json out.json PRES DOCX
#
# Output: the JSON report on stdout (or in --json FILE) and a one-line
# summary on stderr. Exit 0 when nothing is short, missing or out of order,
# 1 when something is, 2 on a usage error.

require "json"
require "digest"
require "optparse"
require "moxml"
require "zip"
require "diff/lcs"

module DocxContentCheck
  TYPES = %w[headings paragraphs tables table_rows table_cells figures images
             footnotes formulas math].freeze

  # Per-block counts carried in Block#meta, and the type each one reports to.
  META_TYPES = { rows: "table_rows", cells: "table_cells", images: "images",
                 math: "math" }.freeze

  # Block types that may be matched by position (and declared moved) when
  # their digest does not match: a table's cell text, a figure's caption or
  # a formula's math may change in Word, and a formula whose math is empty
  # or repeated has no digest.
  UNKEYED = %w[tables figures formulas].freeze

  # How alike two text blocks in the same place must be to count as one
  # block whose text changed (see Report#likeness).
  MIN_LIKENESS = 0.5

  # +key+ is a digest of the block's text and +words+ a set of digests of
  # its words: both stay in memory and never reach the report.
  Block = Struct.new(:type, :key, :id, :meta, :words) do
    def token
      "#{type}:#{key}"
    end

    def self.of(type, text, id, meta)
      new(type, nil, id, meta).retext(text)
    end

    # Sets the digests of +text+ as the block's key and words.
    def retext(text)
      text ||= ""
      self.key = DocxContentCheck.digest(text)
      self.words = DocxContentCheck.words(text)
      self
    end
  end

  def self.digest(text)
    norm = text.unicode_normalize(:nfkc).downcase.gsub(/[^\p{L}\p{N}]/, "")
    norm.empty? ? nil : Digest::SHA256.hexdigest(norm)[0, 16]
  end

  def self.words(text)
    words = text.unicode_normalize(:nfkc).downcase.scan(/[\p{L}\p{N}]+/)
    Set.new(words) { |w| Digest::SHA256.hexdigest(w)[0, 12] }
  end

  # A formula key that more than one formula of the document has cannot
  # tell them apart: those formulas match by position.
  def self.unkey_repeated_formulas(blocks)
    formulas = blocks.select { |b| b.type == "formulas" }
    counts = formulas.filter_map(&:key).tally
    formulas.each { |b| b.key = nil if counts.fetch(b.key, 0) > 1 }
  end

  def self.zero_counts
    META_TYPES.keys.to_h { |k| [k, 0] }
  end

  # Reads XML through Moxml (leptris), by local name: a DOCX part puts
  # its elements (w:p, m:oMath) and its attributes (w:val) in a
  # namespace, and the presentation XML has a default namespace; the
  # walk reads both without binding or stripping prefixes.
  module Xml
    module_function

    def parse(xml)
      Moxml.new(:leptris).parse(xml)
    end

    # The +name+ attribute of +elem+ (nil when absent).
    def attr(elem, name)
      return nil unless elem

      elem.attribute_pairs.find { |key, _| key == name }&.last
    end

    # The first element child of +node+ named +name+ (nil when absent).
    def child(node, name)
      return nil unless node

      node.element_children.find { |c| c.name == name }
    end

    # The descendant of +node+ reached through the child names +names+.
    def at_path(node, *names)
      names.reduce(node) { |current, name| child(current, name) }
    end

    # Every element of +doc+ named +name+.
    def elements(doc, name)
      root = doc.root
      return [] unless root

      ([root] + root.descendants.to_a)
        .select { |n| n.element? && n.name == name }
    end
  end

  # Reads the presentation XML.
  class Presentation
    # Subtrees that are not rendered: metadata, and the semantic originals
    # that the presentation stage shadows with an fmt-* rendering.
    SKIP = %w[bibdata metanorma-extension localized-strings
              presentation-metadata title name stem xref eref origin link
              concept preferred admitted deprecates definition termsource
              source identifier fn fmt-xref-label fmt-fn-label index bookmark
              annotation-container review-container].freeze

    # A picture is one image: an SVG inlined into an <image> (isodoc's
    # svg_extract), or an <image> nested in another, is part of it. Its
    # images and text are not counted, so the walk does not go inside.
    OPAQUE = %w[image svg].freeze

    # Text that is not compared: math is counted on its own.
    TEXT_SKIP = (SKIP + OPAQUE + %w[fmt-stem]).freeze

    # Elements that stand for white space between words.
    BREAKS = %w[tab br].freeze

    SECTIONS = %w[clause annex appendix foreword introduction references
                  terms definitions abstract acknowledgements executivesummary
                  indexsect].freeze

    # Blocks inside a figure that are not the figure's paragraphs.
    NESTED_BLOCKS = %w[table figure].freeze

    # Parts of a figure or formula that Word renders as paragraphs of their
    # own, not in the picture or the display math.
    KEY_PARTS = %w[key dl p note].freeze

    COUNTED = { "tr" => :rows, "td" => :cells, "th" => :cells,
                "image" => :images, "fmt-stem" => :math }.freeze

    # Tables, figures, formulas, paragraphs and footnote bodies are leaves of
    # the walk: everything inside them belongs to them. Table footnotes stay
    # in the table (they are table notes, not Word footnotes).
    HANDLERS = { "table" => :table, "figure" => :figure,
                 "formula" => :formula, "fmt-fn-body" => :footnote,
                 "fmt-title" => :heading, "p" => :paragraph,
                 "dt" => :paragraph, "bibitem" => :bibitem,
                 "sourcecode" => :sourcecode,
                 "fmt-termsource" => :term_source }.freeze

    # The MathML elements that carry a formula's text.
    MATH_TOKENS = %w[mi mn mo mtext ms].freeze

    # What makes a figure a picture in Word.
    PICTURES = %w[image svg].freeze

    # The child elements of a table that hold its rows.
    ROW_GROUPS = %w[thead tbody tfoot].freeze

    # The rendered part of a bibliography entry; the rest of <bibitem> is
    # citation metadata.
    BIBITEM_TEXT = %w[biblio-tag formattedref].freeze

    # The rendered part of a source code block; <body> is the source.
    SOURCECODE_TEXT = %w[fmt-sourcecode].freeze

    attr_reader :blocks, :footnotes, :counts

    def initialize(xml)
      @blocks = []
      @footnotes = []
      @counts = Hash.new(0)
      walk(root(xml))
      DocxContentCheck.unkey_repeated_formulas(@blocks)
    end

    private

    def root(xml)
      doc = parse(xml)
      unless doc.root
        raise ArgumentError,
              "the presentation XML has no root element"
      end

      doc.root
    end

    # An empty or malformed document has no root element to walk.
    def parse(xml)
      Xml.parse(xml)
    rescue Moxml::Error => e
      raise ArgumentError,
            "the presentation XML has no root element " \
            "(#{e.message.lines.first.strip})"
    end

    # A hidden element (a bibliography entry, a references section whose
    # entries are all hidden) is not rendered.
    def walk(node)
      node.element_children.each do |el|
        next if SKIP.include?(el.name) || Xml.attr(el, "hidden") == "true"

        handler = HANDLERS[el.name]
        handler ? send(handler, el) : tally_and_walk(el)
      end
    end

    def tally_and_walk(elem)
      kind = COUNTED[elem.name]
      @counts[META_TYPES[kind]] += 1 if kind
      walk(elem) unless OPAQUE.include?(elem.name)
    end

    # Every count in +elem+ goes to the totals; the block carries those
    # outside the +own_parts+ only.
    def counted_block(type, elem, text: nil, own_parts: [])
      META_TYPES.each { |key, t| @counts[t] += sub_counts(elem)[key] }
      add_block(type, text, elem, sub_counts(elem, skip: own_parts))
    end

    # A table is keyed on the text of its cells (not its caption or notes).
    def table(elem)
      text = table_rows(elem).map { |tr| Presentation.visible_text(tr) }.join
      counted_block("tables", elem, text: text)
    end

    # The rows of a table, not those of a table nested in its cells.
    def table_rows(elem)
      parts = elem.element_children.flat_map do |c|
        ROW_GROUPS.include?(c.name) ? c.element_children : [c]
      end
      parts.select { |r| r.name == "tr" }
    end

    # The "where" key of a formula still counts as paragraphs. Its math (a
    # <dt> variable, math in a "where" paragraph) is in those paragraphs in
    # Word, not in the display math: it counts in the math total only.
    def formula(elem)
      counted_block("formulas", elem, text: math_text(elem),
                                      own_parts: KEY_PARTS)
      walk_paragraphs(elem)
    end

    # The formula's own math as the text of its token elements, without
    # whitespace (the "where" key is not part of it).
    def math_text(formula)
      Presentation.each_visible(formula, skip: KEY_PARTS)
        .select { |el| MATH_TOKENS.include?(el.name) }
        .map { |el| el.text.gsub(/\s+/, "") }.join
    end

    # A figure that holds subfigures is not one picture in Word: its
    # subfigures are. A figure without a picture of its own (pseudocode) is
    # its paragraphs in Word. Paragraphs inside a figure (notes, keys) still
    # count as paragraphs; the figure's images and math were counted with
    # the figure. A figure is keyed on its caption.
    def figure(elem)
      return walk_subfigures(elem) unless picture?(elem)

      counted_block("figures", elem, text: caption(elem),
                                     own_parts: KEY_PARTS)
      walk_paragraphs(elem)
    end

    # In Word the figure's caption comes after its subfigures and names the
    # first picture since the last caption (see Docx#name_figures): here it
    # keys the first uncaptioned subfigure after the last captioned one.
    def walk_subfigures(elem)
      start = @blocks.size
      walk(elem)
      text = caption(elem)
      target = uncaptioned_after_last_caption(@blocks[start..])
      target.retext(text) if text && target
    end

    def uncaptioned_after_last_caption(blocks)
      figures = blocks.select { |b| b.type == "figures" }
      figures[((figures.rindex(&:key) || -1) + 1)..].first
    end

    def picture?(figure)
      parts = Presentation.each_visible(figure, skip: KEY_PARTS).map(&:name)
      parts.none?("figure") && parts.intersect?(PICTURES)
    end

    def caption(figure)
      name = figure.element_children.find { |c| c.name == "fmt-name" }
      name && Presentation.visible_text(name)
    end

    def walk_paragraphs(node)
      node.element_children.each do |el|
        next if (SKIP + NESTED_BLOCKS + OPAQUE).include?(el.name)

        el.name == "p" ? add_paragraph(el, counted: true) : walk_paragraphs(el)
      end
    end

    # The presentation stage moves a figure's footnotes into its key: Word
    # renders them as key paragraphs, not as document footnotes. A figure
    # with a picture reads them with walk_paragraphs; a figure with
    # subfigures or without a picture walks to here.
    def footnote(elem)
      return walk(elem) if elem.ancestors.any? { |a| a.name == "figure" }

      @footnotes << Block.of("footnotes", Presentation.visible_text(elem),
                             ident(elem), {})
    end

    def heading(elem)
      parent = elem.parent
      return unless SECTIONS.include?(parent.name)
      # An inline heading is a run in the paragraph that follows it.
      return if Xml.attr(parent, "inline-header") == "true"

      meta = sub_counts(elem)
      tally_inline(meta)
      add_block("headings", Presentation.visible_text(elem), elem, meta)
    end

    def paragraph(elem)
      add_paragraph(elem, counted: false)
    end

    # A rendered bibliography entry is one paragraph in Word.
    def bibitem(elem)
      rendered_paragraph(elem, BIBITEM_TEXT)
    end

    # Source code renders as paragraphs in Word, its callout annotations
    # after it.
    def sourcecode(elem)
      rendered_paragraph(elem, SOURCECODE_TEXT)
      elem.element_children.each do |c|
        walk(c) if c.name == "callout-annotation"
      end
    end

    # The rendered "[SOURCE: ...]" of a term is one paragraph in Word; its
    # text is not in a <p>. It has no id of its own in the presentation
    # XML: it is reported against its term.
    def term_source(elem)
      id = Xml.attr(elem, "id") ? ident(elem) : ident(elem.parent)
      add_paragraph(elem, counted: false, id: id)
    end

    # A paragraph whose text, math and images are in the +parts+ children of
    # +elem+ only.
    def rendered_paragraph(elem, parts)
      rendered = elem.element_children.select { |c| parts.include?(c.name) }
      text = rendered.map { |c| Presentation.visible_text(c) }.join
      meta = summed_counts(rendered)
      tally_inline(meta)
      add_block("paragraphs", text, elem, meta)
    end

    def summed_counts(elems)
      elems.map { |c| sub_counts(c) }
        .reduce(DocxContentCheck.zero_counts) do |sum, counts|
          sum.merge(counts) { |_, x, y| x + y }
        end
    end

    def add_paragraph(elem, counted:, id: ident(elem))
      meta = sub_counts(elem)
      tally_inline(meta) unless counted
      text = Presentation.visible_text(elem)
      return if DocxContentCheck.digest(text).nil? && meta.values.sum.zero?

      @blocks << Block.of(paragraph_type(text, meta), text, id, meta)
    end

    # The math and images of a paragraph go to the totals.
    def tally_inline(meta)
      %i[math images].each { |k| @counts[META_TYPES[k]] += meta[k] }
    end

    # A paragraph that is only images is a picture paragraph in Word, which
    # cannot be told from an uncaptioned figure: it counts as a figure, in a
    # figure key too.
    def paragraph_type(text, meta)
      picture_only = DocxContentCheck.digest(text).nil? &&
        meta[:images].positive? && meta[:math].zero?
      picture_only ? "figures" : "paragraphs"
    end

    def add_block(type, text, elem, meta)
      @blocks << Block.of(type, text, ident(elem), meta)
    end

    def ident(elem)
      Xml.attr(elem, "id") || Xml.attr(elem, "original-id") ||
        Xml.attr(elem, "semx-id") || Xml.attr(elem, "anchor") || elem.path
    end

    # Counts in +elem+, leaving out the subtrees named in +skip+.
    def sub_counts(elem, skip: [])
      counts = DocxContentCheck.zero_counts
      Presentation.each_visible(elem, skip: skip) do |el|
        kind = COUNTED[el.name]
        counts[kind] += 1 if kind
      end
      counts
    end

    class << self
      def each_visible(node, skip: [], &block)
        return enum_for(:each_visible, node, skip: skip) unless block

        node.element_children.each do |el|
          next if SKIP.include?(el.name) || skip.include?(el.name)

          yield el
          each_visible(el, skip: skip, &block) unless OPAQUE.include?(el.name)
        end
      end

      # A tab or line break separates words ("1<tab/>Scope").
      def visible_text(node)
        node.children.map do |c|
          if c.text? then c.text
          elsif BREAKS.include?(c.name) then " "
          elsif c.element? && !TEXT_SKIP.include?(c.name) then visible_text(c)
          else ""
          end
        end.join
      end
    end
  end

  # Reads the DOCX package.
  class Docx
    NOTE_SEPARATORS = %w[separator continuationSeparator
                         continuationNotice].freeze

    # mc:Fallback repeats the mc:Choice content; deleted text is not shown.
    HIDDEN = %w[Fallback del].freeze
    PICTURES = %w[drawing imagedata].freeze
    BREAKS = %w[tab br cr].freeze

    # Block types matched on their text.
    TEXT_TYPES = %w[headings paragraphs].freeze

    COUNTED = { "tr" => :rows, "tc" => :cells, "drawing" => :images,
                "imagedata" => :images, "oMath" => :math }.freeze

    attr_reader :blocks, :footnotes, :counts, :header_footer_keys,
                :caption_groups

    def initialize(path)
      parts = read_parts(path)
      @styles = parse_styles(parts["word/styles.xml"])
      @blocks = []
      @events = []
      @caption_groups = []
      read_body(parts, path)
      @footnotes = read_notes(parts)
      @header_footer_keys = read_header_footer(parts)
    end

    private

    def read_body(parts, path)
      doc = parse(parts["word/document.xml"])
      body = doc && Xml.elements(doc, "body").first
      raise ArgumentError, "no word/document.xml body in #{path}" unless body

      @counts = sub_counts(body).to_h { |key, n| [META_TYPES.fetch(key), n] }
      walk(body)
      name_figures
      DocxContentCheck.unkey_repeated_formulas(@blocks)
    end

    def read_parts(path)
      parts = {}
      Zip::File.open(path) do |zip|
        zip.each do |entry|
          next unless entry.name.match?(%r{\Aword/[^/]+\.xml\z})

          parts[entry.name] = entry.get_input_stream.read
        end
      end
      parts
    end

    def parse(xml)
      xml && Xml.parse(xml)
    rescue Moxml::Error
      nil
    end

    def parse_styles(xml)
      doc = parse(xml)
      return {} unless doc

      Xml.elements(doc, "style").to_h do |s|
        id = Xml.attr(s, "styleId")
        [id, { id: id,
               name: Xml.attr(Xml.child(s, "name"), "val").to_s,
               outline: Xml.attr(Xml.at_path(s, "pPr", "outlineLvl"),
                                 "val"),
               based_on: Xml.attr(Xml.child(s, "basedOn"), "val") }]
      end
    end

    def visible(node, acc = [])
      node.element_children.each do |el|
        next if HIDDEN.include?(el.name)

        acc << el
        visible(el, acc)
      end
      acc
    end

    # A vertically merged continuation cell, or VML imagedata that repeats a
    # drawing, is not counted again.
    def repeat?(elem)
      (elem.name == "tc" && continuation?(elem)) ||
        (elem.name == "imagedata" && inside?(elem, "drawing"))
    end

    def continuation?(cell)
      merge = Xml.at_path(cell, "tcPr", "vMerge")
      merge && Xml.attr(merge, "val") != "restart"
    end

    def inside?(elem, name)
      elem.ancestors.any? { |a| a.name == name }
    end

    def walk(node)
      node.element_children.each do |el|
        case el.name
        when "p" then paragraph(el)
        when "tbl" then add("tables", el, text(el))
        when "sectPr", *HIDDEN then next
        else walk(el)
        end
      end
    end

    # Each picture paragraph is one figure: a figure with subfigures is
    # counted by its subfigures on the presentation side.
    def paragraph(para)
      kind = classify(para)
      return name_figure(para) if kind == :caption
      return unless kind

      text = TEXT_TYPES.include?(kind) ? text(para) : nil
      text = math_text(para) if kind == "formulas"
      add(kind, para, text)
    end

    # The display math as its m:t text, without whitespace.
    def math_text(para)
      visible(para).select { |e| e.name == "t" && inside?(e, "oMath") }
        .map { |e| e.text.gsub(/\s+/, "") }.join
    end

    def classify(para)
      style = style_info(para)
      return nil if style[:toc_entry]

      structural_kind(para) || text_kind(para, style)
    end

    def name_figure(caption)
      @events << [:caption, text(caption)]
    end

    # Gives each caption to its figure once the whole body is read. A
    # caption names the first figure since the last caption, heading or
    # table: its key paragraphs may come between, and a subfigure caption
    # follows each subfigure. When several pictures came before it, they are
    # kept as a caption group: an uncaptioned figure before the captioned one
    # cannot be told from a key picture after it here (see
    # Report#settle_caption_groups).
    #
    # When the document puts its captions before their pictures, a caption
    # right before a figure names that figure. Otherwise a caption with no
    # figure to name is the caption of a dropped picture: it names the next
    # figure only if no caption after that figure names it.
    def name_figures
      @lead = captions_lead?
      @unnamed = []
      @events.each_index { |index| name_at(index) }
      close_figures
    end

    def name_at(index)
      kind, item = @events[index]
      case kind
      when :caption then caption_event(item, index)
      when :figure then figure_event(item, caption_at(index - 1))
      when :barrier then close_figures
      end
    end

    def caption_event(caption, index)
      return if @lead && figure_at?(index + 1)

      name_group(caption)
    end

    def figure_event(figure, ahead)
      return figure.retext(ahead) if @lead && ahead

      @unnamed << [figure, ahead]
    end

    # The text of the caption at event +index+, or nil.
    def caption_at(index)
      kind, text = index.negative? ? nil : @events[index]
      text if kind == :caption
    end

    def figure_at?(index)
      @events[index]&.first == :figure
    end

    # @unnamed holds [figure, caption right before it] pairs.
    def name_group(caption)
      return if @unnamed.empty?

      @unnamed.first.first.retext(caption)
      @caption_groups << @unnamed.map(&:first) if @unnamed.size > 1
      @unnamed = []
    end

    # Figures that no caption after them named take the caption right
    # before them.
    def close_figures
      @unnamed.each { |figure, ahead| figure.retext(ahead) if ahead }
      @unnamed = []
    end

    # True when more captions come right before a figure than after one.
    def captions_lead?
      leading = @events.each_index.count do |index|
        caption_at(index) && figure_at?(index + 1)
      end
      leading > captions_after_figures
    end

    # Captions with a figure since the last caption, heading or table.
    def captions_after_figures
      seen = false
      @events.count do |kind, _|
        after = kind == :caption && seen
        seen = kind == :figure || (seen && kind == :block)
        after
      end
    end

    # A picture with text around it is an inline image of a paragraph.
    def structural_kind(para)
      return "figures" if picture_only?(para)

      "formulas" if visible(para).any? { |e| e.name == "oMathPara" }
    end

    def picture_only?(para)
      visible(para).any? { |e| PICTURES.include?(e.name) } &&
        text_key(para).nil?
    end

    def text_kind(para, style)
      return "headings" if style[:heading]
      return :caption if style[:caption]

      "paragraphs" unless blank?(para)
    end

    def blank?(para)
      text_key(para).nil? && visible(para).none? { |e| e.name == "oMath" }
    end

    def add(type, elem, text = nil)
      block = Block.of(type, text, nil, sub_counts(elem))
      @blocks << block
      @events << case type
                 when "figures" then [:figure, block]
                 when "headings", "tables" then [:barrier]
                 else [:block]
                 end
    end

    def sub_counts(elem)
      counts = DocxContentCheck.zero_counts
      visible(elem).each do |el|
        kind = COUNTED[el.name]
        counts[kind] += 1 if kind && !repeat?(el)
      end
      counts
    end

    def style_info(para)
      chain = style_chain(Xml.attr(Xml.at_path(para, "pPr", "pStyle"),
                                   "val"))
      own = chain.first ? "#{chain.first[:id]} #{chain.first[:name]}" : ""
      { toc_entry: own.match?(/\btoc ?\d/i), caption: own.match?(/caption/i),
        heading: heading_style?(para, chain) }
    end

    # The paragraph style and the styles it is based on, nearest first.
    def style_chain(id)
      chain = []
      while id && chain.size < 10
        style = @styles.fetch(id) { { id: id, name: "" } }
        chain << style
        id = style[:based_on]
      end
      chain
    end

    # An outline level 0-8, on the paragraph or its styles, or a heading or
    # annex style name.
    def heading_style?(para, chain)
      return true if outline_level(para, chain) < 9

      chain.any? { |s| "#{s[:id]} #{s[:name]}".match?(/heading|annex/i) }
    end

    # The outline level, 9 (body text) when none is set.
    def outline_level(para, chain)
      level = Xml.attr(Xml.at_path(para, "pPr", "outlineLvl"), "val") ||
        chain.filter_map { |s| s[:outline] }.first
      (level || 9).to_i
    end

    def text_key(node)
      DocxContentCheck.digest(text(node))
    end

    # A tab or line break run separates words.
    def text(node)
      visible(node).filter_map do |e|
        next if inside?(e, "oMath")

        if e.name == "t" then e.text
        elsif BREAKS.include?(e.name) then " "
        end
      end.join
    end

    def read_notes(parts)
      %w[footnotes endnotes].flat_map do |kind|
        doc = parse(parts["word/#{kind}.xml"])
        next [] unless doc

        Xml.elements(doc, kind.chomp("s")).filter_map do |note|
          next if NOTE_SEPARATORS.include?(Xml.attr(note, "type"))

          Block.of("footnotes", text(note), nil, {})
        end
      end
    end

    def read_header_footer(parts)
      xmls = parts.select do |n, _|
        n.match?(%r{\Aword/(header|footer)\d*\.xml\z})
      end
      xmls.values.flat_map do |xml|
        doc = parse(xml)
        doc ? Xml.elements(doc, "p").filter_map { |p| text_key(p) } : []
      end.uniq
    end
  end

  # Diff::LCS callbacks: the matched index pairs and, for each unmatched
  # index, the number of matches before it (its gap).
  class Traversal
    attr_reader :pairs, :gaps_a, :gaps_b

    def initialize
      @pairs = []
      @gaps_a = {}
      @gaps_b = {}
    end

    def match(event)
      @pairs << [event.old_position, event.new_position]
    end

    def discard_a(event)
      @gaps_a[event.old_position] = @pairs.size
    end

    def discard_b(event)
      @gaps_b[event.new_position] = @pairs.size
    end
  end

  # Compares the two sides and builds the report.
  class Report
    def initialize(pres, docx)
      @pres = pres
      @docx = docx
      @types = TYPES.to_h do |t|
        [t, { "expected" => 0, "found" => 0, "missing" => 0,
              "missing_ids" => [], "text_differs" => 0 }]
      end
      @out_of_order = []
      settle_caption_groups
    end

    def to_h
      tally_counts
      align_blocks
      match_footnotes
      @types.each_value do |v|
        v["missing"] = [v["expected"] - v["found"], 0].max
        v["missing_ids"].uniq!
      end
      { "ok" => ok?, "types" => @types,
        "order" => { "out_of_order" => @out_of_order.size,
                     "out_of_order_ids" => @out_of_order } }
    end

    private

    def ok?
      @out_of_order.empty? &&
        @types.each_value.all? do |v|
          v["found"] >= v["expected"] && v["missing_ids"].empty?
        end
    end

    def tally_counts
      expected = counts_of(@pres)
      found = counts_of(@docx)
      @types.each do |t, v|
        v["expected"] = expected[t]
        v["found"] = found[t]
      end
    end

    def counts_of(side)
      counts = Hash.new(0).merge(side.counts)
      side.blocks.each { |b| counts[b.type] += 1 }
      counts["footnotes"] = side.footnotes.size
      counts
    end

    # A caption after several DOCX pictures names the first of them. Its
    # presentation figure says which: one uncaptioned figure (or picture
    # paragraph) just before it per picture it is moved by; key pictures
    # come after it.
    def settle_caption_groups
      @docx.caption_groups.each do |group|
        at = figure_index(group.first.key)
        next unless at

        target = group[[uncaptioned_before(at), group.size - 1].min]
        move_caption(group.first, target) unless target.equal?(group.first)
      end
    end

    def figure_index(key)
      @pres.blocks.index { |b| b.type == "figures" && b.key == key }
    end

    def move_caption(from, to)
      to.key = from.key
      to.words = from.words
      from.retext(nil)
    end

    # The uncaptioned figures right before presentation block +at+.
    def uncaptioned_before(at)
      @pres.blocks[0...at].reverse
        .take_while { |b| b.type == "figures" && b.key.nil? }.size
    end

    def align_blocks
      @left = @pres.blocks
      @right = @docx.blocks
      lcs.each { |i, j| compare_meta(@left[i], @right[j]) }
      pair_moved_by_digest
      pair_in_gaps
      pair_moved_by_type
      @gaps_a.each_key { |i| missing(@left[i]) }
      relocate_to_headers
    end

    def lcs
      traversal = Traversal.new
      Diff::LCS.traverse_sequences(@left.map(&:token), @right.map(&:token),
                                   traversal)
      @gaps_a = traversal.gaps_a
      @gaps_b = traversal.gaps_b
      traversal.pairs
    end

    # Pairs each unmatched presentation block with the first unmatched DOCX
    # block that +accept+ takes. Hash#delete is allowed while iterating.
    def pair_unmatched(accept, &)
      @gaps_a.each_key do |i|
        j = @gaps_b.each_key.find { |k| accept.call(@left[i], @right[k]) }
        take(i, j, &) if j
      end
    end

    # Pairs a presentation block with a DOCX block (by index): yields the
    # presentation block, compares their counts and takes both out.
    def take(pres_index, docx_index)
      yield @left[pres_index]
      compare_meta(@left[pres_index], @right[docx_index])
      @gaps_a.delete(pres_index)
      @gaps_b.delete(docx_index)
    end

    # The same text found in another place of the DOCX.
    def pair_moved_by_digest
      same = ->(a, b) { a.key && a.token == b.token }
      pair_unmatched(same) { |blk| @out_of_order << blk.id }
    end

    # Same type, same place: a position-only block, or a text block alike
    # enough in its words and counts (present, text differs). The most
    # alike pairs are taken first, so a dropped block is not paired with
    # its changed neighbour's DOCX counterpart.
    def pair_in_gaps
      ranked = candidates_in_gaps.sort_by { |score, i, k| [-score, i, k] }
      ranked.each do |_, i, k|
        next unless @gaps_a.key?(i) && @gaps_b.key?(k)

        take(i, k) { |blk| count_text_change(blk) }
      end
    end

    def count_text_change(blk)
      @types[blk.type]["text_differs"] += 1 if blk.key
    end

    def candidates_in_gaps
      by_gap = @gaps_b.keys.group_by { |k| @gaps_b[k] }
      @gaps_a.flat_map do |i, gap|
        by_gap.fetch(gap, []).filter_map do |k|
          score = likeness(@left[i], @right[k])
          [score, i, k] if score >= MIN_LIKENESS
        end
      end
    end

    # The share of words in common, plus 1 for tables, figures and formulas
    # of one type (alike by position) or a half for text blocks with words
    # in common when the same nonzero counts (math, images) come along. 0
    # across types.
    def likeness(pres_block, docx_block)
      return 0 unless pres_block.type == docx_block.type

      share = word_share(pres_block.words, docx_block.words)
      return share + 1 if UNKEYED.include?(pres_block.type)
      return share if share.zero?

      share + count_bonus(pres_block, docx_block)
    end

    def word_share(left, right)
      union = (left | right).size
      union.zero? ? 0 : (left & right).size.fdiv(union)
    end

    def count_bonus(pres_block, docx_block)
      counted = pres_block.meta.values.any?(&:positive?)
      counted && pres_block.meta == docx_block.meta ? 0.5 : 0
    end

    # A table, figure or formula in another gap, when a digest cannot tell
    # it apart: two blocks whose digests both exist and differ are not one
    # block moved (a dropped table is not an unrelated table elsewhere).
    def pair_moved_by_type
      same = lambda do |a, b|
        UNKEYED.include?(a.type) && a.type == b.type &&
          (a.key.nil? || b.key.nil?)
      end
      pair_unmatched(same) { |blk| @out_of_order << blk.id }
    end

    # A paragraph the body lost but a header or footer has is found.
    def relocate_to_headers
      paragraphs = @types["paragraphs"]
      found = in_header_footer(paragraphs["missing_ids"])
      found.each { |b| paragraphs["missing_ids"].delete(b.id) }
      paragraphs["found"] += found.size
    end

    # The missing paragraphs (by id) whose text a header or footer has.
    def in_header_footer(ids)
      @pres.blocks.select do |b|
        b.type == "paragraphs" && ids.include?(b.id) &&
          @docx.header_footer_keys.include?(b.key)
      end
    end

    def compare_meta(pres_block, docx_block)
      META_TYPES.each do |key, type|
        next unless docx_block.meta.fetch(key,
                                          0) < pres_block.meta.fetch(key, 0)

        @types[type]["missing_ids"] << pres_block.id
      end
    end

    def missing(blk)
      @types[blk.type]["missing_ids"] << blk.id
      META_TYPES.each do |key, type|
        @types[type]["missing_ids"] << blk.id if blk.meta.fetch(key,
                                                                0).positive?
      end
    end

    # Footnotes pair on the same text, then on shared words, then by
    # position.
    def match_footnotes
      right = @docx.footnotes.dup
      left = @pres.footnotes.reject { |note| take_same_key(right, note) }
      unpaired = unpaired_footnotes(left, right)
      record_footnotes(left.size - unpaired.size, unpaired)
    end

    # The +left+ footnotes that no +right+ footnote pairs with: the most
    # alike pair first, so a dropped footnote does not take its reworded
    # neighbour's match; the rest by position.
    def unpaired_footnotes(left, right)
      alike = alike_footnotes(left, right)
      rest = left.reject.with_index { |_, i| alike.key?(i) }
      rest.drop(right.size - alike.size)
    end

    def record_footnotes(changed, unpaired)
      notes = @types["footnotes"]
      notes["text_differs"] += changed
      notes["missing_ids"].concat(unpaired.map(&:id))
    end

    # The +left+ index => +right+ index pairs of footnotes alike in their
    # words, most alike first, each footnote in one pair at most.
    def alike_footnotes(left, right)
      alike_pairs(left, right).each_with_object({}) do |(_, i, k), pairs|
        pairs[i] = k unless pairs.key?(i) || pairs.value?(k)
      end
    end

    def alike_pairs(left, right)
      scored = left.each_with_index.flat_map do |l, i|
        right.each_with_index.map do |r, k|
          [word_share(l.words, r.words), i, k]
        end
      end
      scored.select { |share, _, _| share >= MIN_LIKENESS }
        .sort_by { |share, i, k| [-share, i, k] }
    end

    def take_same_key(list, note)
      idx = note.key && list.index { |m| m.key == note.key }
      idx && list.delete_at(idx)
    end
  end

  def self.check(presentation_xml_path, docx_path)
    pres = Presentation.new(File.read(presentation_xml_path, encoding: "UTF-8"))
    docx = Docx.new(docx_path)
    { "presentation_xml" => File.basename(presentation_xml_path),
      "docx" => File.basename(docx_path) }.merge(Report.new(pres, docx).to_h)
  end

  def self.summary(report)
    parts = TYPES.map { |t| summary_part(t, report["types"][t]) }
    order = report["order"]["out_of_order"]
    parts << "out_of_order #{order}" if order.positive?
    "docx-content-check #{report['ok'] ? 'OK' : 'FAIL'}: #{parts.join(', ')}"
  end

  def self.summary_part(type, counts)
    part = "#{type} #{counts['found']}/#{counts['expected']}"
    part += " (-#{counts['missing']})" if counts["missing"].positive?
    part += " [#{counts['missing_ids'].size} ids]" if counts["missing_ids"].any?
    part
  end

  # Command line entry point.
  module CLI
    BANNER = "Usage: docx_content_check.rb [--json FILE] PRESENTATION_XML DOCX"

    def self.run(argv, out: $stdout, err: $stderr)
      files, json_path = parse(argv)
      return usage(err) unless files

      report = DocxContentCheck.check(*files)
      write(report, json_path, out)
      err.puts DocxContentCheck.summary(report)
      report["ok"] ? 0 : 1
    rescue OptionParser::ParseError, ArgumentError, Zip::Error,
           SystemCallError => e
      err.puts "docx-content-check: #{e.message}"
      2
    end

    def self.parse(argv)
      json_path = nil
      files = OptionParser.new(BANNER) do |o|
        o.on("--json FILE", "write the JSON report to FILE") do |f|
          json_path = f
        end
      end.parse(argv)
      valid = files.size == 2 && files.all? { |f| File.file?(f) }
      [valid ? files : nil, json_path]
    end

    def self.usage(err)
      err.puts BANNER
      2
    end

    def self.write(report, path, out)
      json = JSON.pretty_generate(report)
      path ? File.write(path, "#{json}\n") : out.puts(json)
    end
  end
end

exit DocxContentCheck::CLI.run(ARGV) if $PROGRAM_NAME == __FILE__
