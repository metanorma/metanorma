# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Renders a ParagraphBlock: applies style resolution, context-aware
      # body styling, and inline content.
      #
      # Skips body-level title paragraphs (class "zzSTDTitle" /
      # "zzSTDTitle1") because the presentation XML may inject them as
      # duplicates of the cover-page title. The adapter emits the
      # canonical middle-title paragraph itself (Adapter#render_middle_title).
      #
      # When a paragraph carries block-level children (e.g. <note>
      # embedded mid-paragraph, as the presentation XML does for notes
      # attached to a sentence), the renderer splits the paragraph at
      # each block boundary: inline content before the block becomes a
      # paragraph; the block is dispatched as a sibling through the
      # Adapter's walker; inline content after the block becomes a new
      # paragraph with the same style. This is required because OOXML
      # cannot nest a block inside a paragraph.
      class ParagraphRenderer
        include Base
        include ModelUtils

        # Class attribute pattern matching body-level title paragraphs
        # that the presentation XML injects as duplicates of the cover
        # title. The adapter emits its own zzSTDTitle paragraph from
        # bibdata; any XML-injected copy must be suppressed.
        BODY_TITLE_CLASS_PATTERN = /\AzzSTDTitle\d?\z/

        # Whether +node+ is a body title paragraph (zzSTDTitle, zzSTDTitle1...).
        def self.body_title?(node)
          return false unless node.is_a?(Lutaml::Model::Serializable)
          return false unless node.class.attributes.key?(:class_attr)

          BODY_TITLE_CLASS_PATTERN.match?(node.class_attr.to_s)
        end

        # Block element classes that may appear inside a <p> in the
        # presentation XML. When encountered, the renderer splits the
        # paragraph and dispatches the block as a sibling. Adding a
        # new embeddable block type = adding its class here (OCP).
        BLOCK_ELEMENT_CLASSES = [
          Metanorma::Document::Components::Blocks::NoteBlock,
        ].freeze

        def render(paragraph, doc)
          if body_title_paragraph?(paragraph)
            return render_body_title(paragraph,
                                     doc)
          end

          if block_child?(paragraph)
            render_split(paragraph, doc)
          else
            render_simple(paragraph, doc)
          end
        end

        # List renderers supply the numbered first paragraph; subsequent
        # inline segments still use the normal paragraph split path.
        def render_with_leading_paragraph(paragraph, doc, para)
          render_split(paragraph, doc, leading: para)
        end

        private

        # The basic converter has no cover page: the presentation XML's
        # body title stays where its displayorder puts it, in the Title
        # style (the adapter then writes no title of its own).
        def render_body_title(paragraph, doc)
          para = build_unstyled_paragraph
          style = @resolver.paragraph_style(:title)
          para.style = style if style
          with_bookmark(paragraph, para) do
            @inline_renderer.render(paragraph, para)
          end
          doc << para
        end

        def render_simple(paragraph, doc)
          para = build_unstyled_paragraph
          apply_style(para, paragraph)
          apply_alignment(para, paragraph)
          with_bookmark(paragraph, para) do
            @inline_renderer.render(paragraph, para)
          end
          @context.mark_zone_paragraph
          doc << para
        end

        # Walk +paragraph+'s element_order, accumulating inline content
        # into the current paragraph. When a block element is hit,
        # flush the current paragraph (if non-empty) and dispatch the
        # block as a sibling. Each contiguous inline run picks up the
        # same paragraph style and alignment as the original <p>.
        def render_split(paragraph, doc, leading: nil)
          state = { current: leading, paragraph: paragraph, bookmark: nil,
                    first: leading.nil?, lead: leading,
                    block_only: block_only?(paragraph) }
          twins = @inline_renderer.fmt_stem_source_ids(paragraph)
          each_ordered_element(paragraph) do |type, obj|
            next if type == :element &&
              @inline_renderer.fmt_twin_of_stem?(obj, twins)

            dispatch_split_element(type, obj, state, doc)
          end
          flush_split(state, doc)
        end

        # True when no child of +paragraph+ opens an output paragraph:
        # every child is a block (a note, say) and there is no text.
        def block_only?(paragraph)
          each_ordered_element(paragraph) do |type, obj|
            return false if type == :text && !obj.to_s.empty?
            return false if type == :element && !block_element?(obj)
          end
          true
        end

        def dispatch_split_element(type, obj, state, doc)
          case type
          when :text then append_split_text(obj, state)
          when :element then dispatch_split_element_node(obj, state, doc)
          end
        end

        def append_split_text(text, state)
          return if text.nil? || text.empty?

          state[:current] ||= start_split_paragraph(state)
          @inline_renderer.add_text(state[:current], text)
        end

        def dispatch_split_element_node(element, state, doc)
          if block_element?(element)
            flush_split(state, doc)
            emit_number_paragraph(doc, state)
            bookmark_unopened_split(state, doc) if state[:block_only]
            @walker.dispatch(element, doc)
          else
            state[:current] ||= start_split_paragraph(state)
            @inline_renderer.dispatch_inline(element, state[:current])
          end
        end

        # A <p> that opens with a block (a note) would otherwise have
        # the queued untitled-clause number consumed inside that block.
        # As for a clause whose first child is not a paragraph, the
        # number gets its own leading paragraph instead.
        def emit_number_paragraph(doc, state)
          return unless @inline_renderer.pending_clause_number?

          para = build_unstyled_paragraph
          style = @resolver.context_body_style
          para.style = style if style
          @inline_renderer.emit_pending_clause_number(para)
          @context.mark_zone_paragraph
          doc << para
          state[:lead] = para
        end

        def flush_split(state, doc)
          return unless state[:current]

          close_split_bookmark(state)
          flush_paragraph(state[:current], doc)
          state[:current] = nil
        end

        # A split <p> that opens no paragraph (a note alone, say) would
        # drop its id bookmark. Ahead of its first block, the bookmark
        # goes on the untitled-clause number paragraph when there is one,
        # else on an empty paragraph of its own, so the target sits before
        # the note. Both use an empty bookmark range, as BookmarkRenderer
        # does for <bookmark>.
        def bookmark_unopened_split(state, doc)
          name = state[:first] && claimed_split_name(state)
          return unless name

          id = @context.next_bookmark_id.to_s
          para = state[:lead] || new_paragraph(state[:paragraph])
          para << Uniword::Wordprocessingml::BookmarkStart.new(id: id,
                                                               name: name)
          para << Uniword::Wordprocessingml::BookmarkEnd.new(id: id)
          flush_paragraph(para, doc) unless state[:lead]
          state[:first] = false
        end

        # The split <p>'s id bookmark name, mapped and claimed like
        # every other id bookmark (see Context#claim_bookmark_name).
        def claimed_split_name(state)
          @context.claim_bookmark_name(bookmark_name(state[:paragraph]))
        end

        # Begin the next output paragraph of a split <p>. The first one
        # carries what render_simple gives the whole <p>: the queued
        # untitled-clause number and the <p>'s own id bookmark (which
        # spans that first paragraph).
        def start_split_paragraph(state)
          para = new_paragraph(state[:paragraph])
          return para unless state[:first]

          state[:first] = false
          @inline_renderer.emit_pending_clause_number(para)
          name = claimed_split_name(state)
          if name
            id = @context.next_bookmark_id.to_s
            para << Uniword::Wordprocessingml::BookmarkStart.new(id: id,
                                                                 name: name)
            state[:bookmark] = id
          end
          para
        end

        def close_split_bookmark(state)
          id = state[:bookmark] or return

          state[:current] << Uniword::Wordprocessingml::BookmarkEnd.new(id: id)
          state[:bookmark] = nil
        end

        def new_paragraph(paragraph)
          para = build_unstyled_paragraph
          apply_style(para, paragraph)
          apply_alignment(para, paragraph)
          para
        end

        def flush_paragraph(para, doc)
          @context.mark_zone_paragraph
          doc << para
        end

        def block_child?(paragraph)
          return false unless ordered?(paragraph)

          paragraph.element_order.any? do |node|
            node.element? && element_is_block?(paragraph, node)
          end
        end

        def element_is_block?(paragraph, element_node)
          attr_name = attribute_name_for_element(paragraph, element_node.name)
          return false unless attr_name

          value = paragraph.public_send(attr_name)
          return false unless value

          values = Array(value)
          values.any? { |v| block_element?(v) }
        end

        def block_element?(obj)
          BLOCK_ELEMENT_CLASSES.any? { |klass| obj.is_a?(klass) }
        end

        def attribute_name_for_element(node, element_name)
          mapping = build_element_mapping(node)
          mapping&.[](element_name)
        end

        def apply_style(para, paragraph)
          explicit = resolve_paragraph_style(paragraph)
          para.style = explicit if explicit
          return if explicit

          context_style = @resolver.context_body_style
          para.style = context_style if context_style
        end

        def apply_alignment(para, paragraph)
          return unless paragraph.class.attributes.key?(:alignment)
          return unless paragraph.alignment

          para.align = paragraph.alignment
        end

        def resolve_paragraph_style(node)
          cls = node.class_attr
          return @resolver.paragraph_style(cls.to_sym) if cls

          return nil unless node.class.attributes.key?(:type)

          type = node.type
          return nil unless type == "floating-title"

          depth = (node.depth || 1).to_i
          @resolver.heading_style(depth)
        end

        def body_title_paragraph?(node)
          self.class.body_title?(node)
        end
      end
    end
  end
end
