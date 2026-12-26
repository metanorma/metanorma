# frozen_string_literal: true

module Metanorma
  module Docx
    # Generates Table of Contents entries from the document model.
    #
    # Walks the model structure to collect section headings and renders
    # them as TOC1/TOC2/TOC3 paragraphs with PAGEREF fields pointing to
    # the section's bookmark.
    #
    # The TOC appears between the copyright page and the Foreword, as a
    # separate content section within the front matter.
    #
    # The entries are wrapped in a single TOC field result: the field
    # begin + instruction + separate open the first entry paragraph and
    # the field end closes the last one, so Word's update-F9 replaces
    # the static entries in place.
    #
    # Each entry follows the reference DOCX structure:
    #   <w:p>
    #     <w:pPr><w:pStyle w:val="TOC1"/></w:pPr>
    #     <w:r><w:t>Foreword</w:t></w:r>
    #     <w:r><w:tab/></w:r>
    #     <w:r><w:fldChar w:fldCharType="begin"/></w:r>
    #     <w:r><w:instrText> PAGEREF _Toc... \h </w:instrText></w:r>
    #     <w:r><w:fldChar w:fldCharType="separate"/></w:r>
    #     <w:r><w:t>1</w:t></w:r>
    #     <w:r><w:fldChar w:fldCharType="end"/></w:r>
    #   </w:p>
    class TocBuilder
      include ModelUtils

      # The heading depth of a document that sets none.
      DEFAULT_LEVELS = 3

      # The titled preface sections the ToC lists beside the clauses.
      PREFACE_ATTRS = %i[abstract foreword introduction acknowledgements
                         executivesummary].freeze

      # The number of heading levels listed.
      attr_writer :levels

      def initialize(resolver, inline_renderer, context)
        @resolver = resolver
        @inline = inline_renderer
        @context = context
        @levels = DEFAULT_LEVELS
      end

      # Render the TOC heading and all entries.
      #
      # The entries form the result of a single TOC field: the field
      # begin + instruction + separate open the first entry paragraph
      # and the field end closes the last one. Word's update-F9
      # therefore regenerates the ToC in place instead of appending a
      # second copy below the static entries (the field and the entries
      # are no longer separate blocks).
      def render(model, doc)
        return unless model

        # Render "Contents" heading
        render_toc_heading(model, doc)

        # Collect entries by walking the model
        entries = collect_entries(model)
        return if entries.empty?

        # Render each TOC entry, wrapping them in the TOC field result
        entries.each_with_index do |entry, index|
          render_toc_entry(entry, doc,
                           open_field: index.zero?,
                           close_field: index == entries.size - 1)
        end

        # No w:updateFields flag in word/settings.xml (owner ruling).
        # The flag used to be set here so Word recomputed the ToC on
        # open, but Word auto-evaluates PAGEREF fields during its
        # on-open pagination with or without the flag, so the flag
        # bought nothing except the "This document contains fields
        # that may refer to other files" prompt on every open. The
        # cached page numbers remain placeholders — the documented
        # tradeoff for DOCX-only compiles, where no pagination data
        # exists until a layout engine runs. When the PDF leg is
        # requested, a future enhancement may bake the harvested
        # numbers into the cached results, but the mechanism must
        # never depend on it.
      end

      private

      # The Word TOC field instruction. The static entries are emitted
      # as the field RESULT (between the separate and the end), so a
      # Word field refresh replaces them wholesale instead of
      # duplicating them.
      #
      # \o "1-N" selects heading 1-N. The basic styles put the preface,
      # annex and bibliography titles in Heading1 too, so a refresh
      # yields the entries cached here.
      def field_instruction
        %( TOC \\o "1-#{@levels}" \\h \\z )
      end

      def render_toc_heading(model, doc)
        para = Uniword::Builder::ParagraphBuilder.new
        para.style = @resolver.paragraph_style(:contents_title)
        clause = model.preface && preface_clauses(model.preface).find do |node|
          toc_clause?(node)
        end
        title = clause && section_heading(clause)
        if title
          @inline.with_heading_annotations_suppressed do
            @inline.render(title, para)
          end
        else
          para << "Contents"
        end
        doc << para
      end

      # A TOC entry holds a reference to the source clause/section node
      # so that the heading's full fmt-title (autonum + delimiter + title)
      # can be rendered inline by the InlineRenderer — preserving the
      # structural separation between section number, tab, and title text.
      TocEntry = Struct.new(:source, :level, :bookmark_name, keyword_init: true)

      def collect_entries(model)
        entries = []

        # Preface entries (Foreword, Introduction)
        if model.preface
          add_preface_entries(entries, model.preface)
        end

        # Body entries (Scope, Terms, etc.) — sorted by displayorder
        # so the TOC matches body order.
        if model.sections
          add_section_entries(entries, model.sections)
        end

        # Annex entries
        Array(model.annex).each do |annex|
          add_annex_entry(entries, annex)
        end

        # Bibliography entry
        if model.bibliography
          add_bibliography_entry(entries, model.bibliography)
        end

        entries
      end

      # In displayorder, as the body draws them.
      def add_preface_entries(entries, preface)
        sections = PREFACE_ATTRS.flat_map do |attr|
          attribute_collection(preface, attr)
        end
        clauses = preface_clauses(preface).reject { |c| toc_clause?(c) }

        (sections + clauses).sort_by.with_index do |node, index|
          [display_order_of(node), index]
        end.each { |node| add_clause_entries(entries, node, 1) }
      end

      # A flavor preface maps <clause> to :clause or (standoc) :content.
      def preface_clauses(preface)
        attribute_collection(preface, :clause) +
          attribute_collection(preface, :content)
      end

      def add_section_entries(entries, sections)
        # Walk top-level children in displayorder so the TOC matches
        # body order. The presentation XML places <references> at the
        # end of <sections> regardless of its displayorder value, so
        # without sorting the Normative references entry would appear
        # at the end of the TOC instead of between Scope and Terms.
        top_level = %i[clause references terms definitions].flat_map do |attr|
          attribute_collection(sections, attr)
        end

        top_level.sort_by { |node| display_order_of(node) }.each do |node|
          add_clause_entries(entries, node, 1)
        end
      end

      def display_order_of(node)
        return 999_999 unless node.is_a?(Lutaml::Model::Serializable)
        return 999_999 unless node.class.attributes.key?(:displayorder)

        node.displayorder || 999_999
      end

      def add_clause_entries(entries, clause, level)
        return if level > @levels

        title = section_heading(clause)
        if title && !@inline.heading_body_empty?(title)
          entries << build_entry(clause,
                                 level)
        end

        section_children(clause).each do |sub|
          add_clause_entries(entries, sub, level + 1)
        end
      end

      def section_children(node)
        attrs = %i[clause terms definitions references]
        children = []
        each_ordered_element(node, allow_filter: attrs) do |type, child|
          children << child if type == :element && !bibliographic_item?(child)
        end
        return children unless children.empty?

        attrs.flat_map do |attr|
          if node.class.attributes.key?(attr)
            Array(node.public_send(attr)).reject do |child|
              bibliographic_item?(child)
            end
          else
            []
          end
        end.sort_by { |child| display_order_of(child) }
      end

      def bibliographic_item?(node)
        node.is_a?(Metanorma::Document::Components::BibData::BibliographicItem)
      end

      def section_heading(node)
        fmt = node.fmt_title if node.class.attributes.key?(:fmt_title)
        title = node.title if node.class.attributes.key?(:title)
        fmt || title
      end

      # The ToC lists the annex entry alone. Annex sub-clauses are
      # excluded (level >= 2 under an annex), matching the PDF engine's
      # rule — entries under an ancestor-or-self annex at level >= 2
      # are skipped — and the annex ToC composition ruling of
      # 2026-10-26, so both output engines agree.
      #
      # An annex with no heading text renders through the untitled
      # path, which carries its _Toc twin on the clause number. A
      # number-only title still lists the annex; with no visible
      # number and no toc variant-title there is no text to list and
      # no entry is written.
      def add_annex_entry(entries, annex)
        title = section_heading(annex)
        if title && !@inline.heading_body_empty?(title)
          entries << build_entry(annex, 1)
        elsif (title && @inline.heading_number_text(title)) ||
            toc_variant_title(annex)
          entry = build_untitled_annex_entry(annex)
          entries << entry if entry
        end
      end

      def build_untitled_annex_entry(annex)
        id = attribute_value(annex, :anchor) || attribute_value(annex, :id)
        return unless id

        TocEntry.new(source: annex, level: 1,
                     bookmark_name: toc_bookmark_for(id, 1))
      end

      def add_bibliography_entry(entries, bib)
        # The <bibliography> wrapper (BibliographySection) carries no
        # title attributes — emitting it renders an entry paragraph
        # with no heading text and a PAGEREF to a bookmark that no
        # body heading carries (the empty bar before "Bibliography"
        # in the ToC). The titled <references> child provides the
        # entry; skip the wrapper when it cannot render a title.
        entries << build_entry(bib, 1) if has_title?(bib)

        section_children(bib).each do |child|
          add_clause_entries(entries, child, has_title?(bib) ? 2 : 1)
        end
      end

      def build_entry(node, level)
        id = attribute_value(node, :anchor) || attribute_value(node, :id)
        TocEntry.new(
          source: node,
          level: level,
          bookmark_name: toc_bookmark_for(id, level),
        )
      end

      # The heading renderers bookmark the registered id with a _Toc
      # twin; the entry points at the twin. A node with no id keeps a
      # synthetic name (it has no heading bookmark to share).
      def toc_bookmark_for(id, level)
        return "_Toc#{object_id}_#{level}" unless id

        @context.toc_targets << id
        Context.toc_bookmark_name(id)
      end

      def has_title?(node)
        return false unless node

        fmt = node.fmt_title if node.class.attributes.key?(:fmt_title)
        t = node.title if node.class.attributes.key?(:title)
        fmt || t
      end

      def toc_clause?(clause)
        # The model maps the XML @type attribute to +type+; there is no
        # +type_attr+ attribute, so testing for it silently disabled
        # the exclusion and leaked the auto-generated Contents clause
        # into the ToC as a spurious self-entry.
        return false unless clause.class.attributes.key?(:type)

        clause.type == "toc"
      end

      # Render the TOC entry: heading text (with autonum + tab + title
      # as separate runs), then a tab, then the PAGEREF field.
      #
      # +open_field+ emits the TOC field begin + instruction + separate
      # at the start of the paragraph (first entry), +close_field+
      # emits the TOC field end at the end of it (last entry) — the
      # entries together form the field result.
      def render_toc_entry(entry, doc, open_field: false, close_field: false)
        para = Uniword::Builder::ParagraphBuilder.new
        para.style = toc_style(entry.level)

        if open_field
          para << field_char_run("begin")
          para << instr_text_run(field_instruction)
          para << field_char_run("separate")
        end

        # The text, tab and page number form one hyperlink to the
        # heading's _Toc bookmark, so the entry is clickable.
        runs = HyperlinkRuns.new(entry.bookmark_name, para)
        render_toc_heading_text(entry.source, runs)
        append_tab(runs)

        # PAGEREF field with a placeholder result: the static result is
        # "1" until Word refreshes the field. Word auto-evaluates
        # PAGEREF during its on-open pagination (no w:updateFields
        # flag is set — see render for the ruling), so the entry's
        # bookmark yields the real page number on open.
        runs << field_char_run("begin")
        runs << instr_text_run(" PAGEREF #{entry.bookmark_name} \\h ")
        runs << field_char_run("separate")
        runs << Uniword::Wordprocessingml::Run.new(text: "1")
        runs << field_char_run("end")

        para << field_char_run("end") if close_field

        doc << para
      end

      # Annex fmt-title includes the obligation omitted by the ToC
      # variant. Flatten its soft breaks for the cached single-line
      # entry; Word rebuilds from the same complete ANNEX heading.
      # Other headings use the ToC variant when available. The label
      # separator becomes a space, leaving only the page-number tab.
      def render_toc_heading_text(node, runs)
        sink = HeadingTextSink.new(runs)
        render_toc_heading_source(node, sink)
      end

      def render_toc_heading_source(node, sink)
        source = if titled_annex?(node)
                   node.fmt_title
                 else
                   toc_variant_title(node) || section_heading(node)
                 end
        return unless source

        @inline.with_heading_annotations_suppressed do
          @inline.render(source, sink)
        end
      end

      # An annex whose fmt-title has heading text: its ToC entry keeps
      # the full title (obligation included).
      def titled_annex?(node)
        node.is_a?(Metanorma::Standoc::Document::Sections::AnnexSection) &&
          node.fmt_title && !@inline.heading_body_empty?(node.fmt_title)
      end

      # Collects an entry's runs into its hyperlink and appends the
      # hyperlink to the paragraph on its first run. An element that is
      # not a run (a bookmark, a nested link) goes to the paragraph in
      # arrival order; hyperlinks cannot nest, so it closes the current
      # hyperlink and the runs that follow open a new one to the same
      # anchor. The text order of the entry is therefore preserved.
      class HyperlinkRuns
        def initialize(anchor, para)
          @anchor = anchor
          @para = para
          @open_link = nil
        end

        def <<(element)
          if element.is_a?(String)
            element = Uniword::Wordprocessingml::Run.new(text: element)
          end
          element = element.build if element.is_a?(Uniword::Builder::RunBuilder)
          if element.is_a?(Uniword::Wordprocessingml::Run)
            open_link.runs << element
          else
            @open_link = nil
            @para << element
          end
          self
        end

        private

        def open_link
          @open_link ||= Uniword::Wordprocessingml::Hyperlink.new(
            anchor: @anchor, history: "1",
          ).tap { |link| @para << link }
        end
      end

      # Inline renderer sink for single-line ToC entry headings. Tabs
      # and soft breaks become spaces; only the page-number tab remains.
      # A run of separators (the annex caption delimiter is two soft
      # breaks) becomes one space, so the entry never shows a double gap.
      class HeadingTextSink
        SPACE = " "

        def initialize(para)
          @para = para
          @after_separator = false
        end

        def <<(element)
          if separator?(element)
            unless @after_separator
              @para << Uniword::Wordprocessingml::Run.new(text: SPACE)
            end
            @after_separator = true
          else
            @para << element
            @after_separator = false
          end
          self
        end

        private

        def separator?(element)
          element.is_a?(Uniword::Wordprocessingml::Run) &&
            (element.tab || element.break)
        end
      end

      def toc_variant_title(node)
        return unless node.class.attributes.key?(:variant_title)

        Array(node.variant_title).find { |v| v.type == "toc" }
      end

      def append_tab(para)
        tab_run = Uniword::Wordprocessingml::Run.new
        tab_run.tab = Uniword::Wordprocessingml::Tab.new
        para << tab_run
      end

      def field_char_run(type)
        Uniword::Wordprocessingml::Run.new(
          field_char: Uniword::Wordprocessingml::FieldChar.new(
            fldCharType: type,
          ),
        )
      end

      def instr_text_run(text)
        Uniword::Wordprocessingml::Run.new(
          instr_text: Uniword::Wordprocessingml::InstrText.new(text: text),
        )
      end

      def toc_style(level)
        key = :"toc#{level}"
        @resolver.paragraph_style(key)
      end
    end
  end
end
