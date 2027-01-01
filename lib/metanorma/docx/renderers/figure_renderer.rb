# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Renders a Figure block: image (or subfigures), name (caption),
      # and Figurenote-styled notes.
      #
      # Era C template provides:
      #   - Dimension50/75/100 paragraph styles for the image (selected
      #     by image width as a percentage of body width)
      #   - Figuretitle for the caption
      #   - Figurenote for figure-attached notes
      #
      # The renderer relies on the Adapter for image source resolution
      # (data URIs, file paths) and Dimension style selection; those
      # helpers are passed in as a proc so the renderer has no
      # file-system or template-specific knowledge.
      class FigureRenderer
        include Base
        include ModelUtils

        # Figure children rendered as ordinary blocks (see
        # #render_body_blocks).
        BODY_BLOCK_ATTRIBUTES = %i[p ol ul].freeze

        def initialize(resolver:, context:, inline_renderer:, walker:,
                       image_renderer:)
          super(resolver: resolver, context: context,
                inline_renderer: inline_renderer, walker: walker)
          @image_renderer = image_renderer
        end

        def render(figure, doc)
          @context.with_figure do
            render_content(figure, doc)
            render_subfigures(figure, doc)
            render_name(figure, doc)
            # The presentation XML puts a figure's key before its notes.
            render_key_list(figure, doc)
            render_notes(figure, doc)
          end
        end

        private

        # What the figure shows: an image, a literal, a sourcecode, or
        # paragraphs and lists.
        def render_content(figure, doc)
          render_image(figure, doc)
          render_literal(figure, doc)
          render_sourcecode(figure, doc)
          render_body_blocks(figure, doc)
        end

        def render_image(figure, doc)
          return unless figure.class.attributes.key?(:image)
          return unless figure.image

          @image_renderer.call(figure.image, doc)
        end

        # A figure whose content is a literal block (<pre>) prints its
        # text in the Code style, line breaks kept.
        def render_literal(figure, doc)
          return unless figure.class.attributes.key?(:pre)

          Array(figure.pre).each do |literal|
            para = build_paragraph(:sourcecode)
            with_preserved_whitespace { @inline_renderer.render(literal, para) }
            doc << para
          end
        end

        # A <sourcecode> nested in a figure goes through the registered
        # sourcecode renderer, which draws its code and its own caption.
        def render_sourcecode(figure, doc)
          return unless figure.class.attributes.key?(:sourcecode)

          Array(figure.sourcecode).each { |code| @walker.dispatch(code, doc) }
        end

        # Paragraphs and lists that are the figure's content (a
        # pseudocode figure holds its lines as <p>) go through the block
        # renderers, in document order, ahead of the caption.
        def render_body_blocks(figure, doc)
          blocks = BODY_BLOCK_ATTRIBUTES.flat_map do |attr|
            figure.class.attributes.key?(attr) ? Array(figure.send(attr)) : []
          end
          return if blocks.empty?

          document_order(figure, blocks).each do |block|
            @walker.dispatch(block, doc)
          end
        end

        def document_order(figure, blocks)
          return blocks unless ordered?(figure)

          # Keyed by identity from the start: equal id-less blocks (two
          # <p>X</p>) are value-equal and would otherwise merge into one.
          pending = {}.compare_by_identity
          blocks.each { |b| pending[b] = true }
          ordered = []
          each_ordered_element(figure) do |type, obj|
            ordered << obj if type == :element && pending.delete(obj)
          end
          ordered + pending.keys
        end

        def with_preserved_whitespace
          @inline_renderer.preserve_whitespace = true
          yield
        ensure
          @inline_renderer.preserve_whitespace = false
        end

        def render_subfigures(figure, doc)
          return unless figure.class.attributes.key?(:figure)

          Array(figure.figure).each { |sub| render(sub, doc) }
        end

        def render_name(figure, doc)
          name = figure_name(figure)
          return unless name

          para = build_paragraph(@resolver.figure_title_style)
          with_bookmark(figure, para) do
            @inline_renderer.render(name, para)
          end
          doc << para
        end

        # Era C: figure notes use the Figurenote style (not the
        # generic Noteindent used by body-level notes).
        def render_notes(figure, doc)
          return unless figure.class.attributes.key?(:note)

          Array(figure.note).each do |note|
            para = build_paragraph(:figure_note)
            @inline_renderer.render(note, para)
            anchor_paragraph(note, para)
            doc << para
          end
        end

        # Era C: figure key lists (a <dl> or <key> child) render as
        # KeyTitle + KeyText paragraphs via DefinitionListRenderer.
        # The :figure zone set by Context#with_figure routes
        # DefinitionListRenderer into its key-list pattern.
        def render_key_list(figure, doc)
          render_inline_dl(figure, doc)
          render_key_element(figure, doc)
        end

        # FigureBlock#dl is a collection (Subfigure#dl a single list):
        # dispatch each list on its own, since the walker drops an Array.
        def render_inline_dl(figure, doc)
          return unless figure.class.attributes.key?(:dl)

          Array(figure.dl).each { |dl| @walker.dispatch(dl, doc) }
        end

        def render_key_element(figure, doc)
          return unless figure.class.attributes.key?(:key)
          return unless figure.key

          render_key_name(figure.key, doc)
          @walker.walk(figure.key, doc)
        end

        # The key's own name ("Key") is a bold keep-with-next paragraph
        # ahead of its entries. It is not KeyTitle, which marks the
        # dt of each dt/dd pair.
        def render_key_name(key, doc)
          return unless key.class.attributes.key?(:name)
          return unless key.name

          para = build_unstyled_paragraph
          para.keep_next
          para << Uniword::Builder::RunBuilder.new.text(collect_text(key.name)).bold
          doc << para
        end

        def figure_name(figure)
          figure.fmt_name || Array(figure.name).first
        end
      end
    end
  end
end
