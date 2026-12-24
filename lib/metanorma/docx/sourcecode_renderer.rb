# frozen_string_literal: true

module Metanorma
  module Docx
    # Renders sourcecode blocks, preserving code text, syntax-highlight
    # spans, and callout markers in their original document order.
    #
    # Each sourcecode block becomes one Code-styled paragraph with line
    # breaks (w:br) between lines. Callouts inside the code are rendered
    # as superscript "(N)" runs. The callout key (the <dl> of
    # fmt-sourcecode, with its title) follows the code; without one the
    # callout annotations are emitted as separate paragraphs.
    #
    # The renderer prefers the structured `fmt_sourcecode` element over
    # `body` (which captures raw XML including callout markup as text).
    class SourcecodeRenderer
      include ModelUtils

      # Inline-level element types to skip when walking fmt_sourcecode.
      # These are block elements that have their own rendering paths
      # (e.g., the callout key dl).
      BLOCK_ELEMENT_TYPES = [
        Metanorma::Document::Components::Lists::DefinitionList,
        Metanorma::Document::Components::Paragraphs::ParagraphBlock,
      ].freeze

      # +block_dispatcher+ renders a block, the callout key list, where
      # this renderer draws: the body walker or the table cell handlers.
      def initialize(resolver, inline_renderer, block_dispatcher:)
        @resolver = resolver
        @inline = inline_renderer
        @block_dispatcher = block_dispatcher
      end

      def render(sourcecode, doc)
        render_code_paragraph(sourcecode, doc)
        render_caption(sourcecode, doc)
        key = callout_key(sourcecode)
        return render_callout_key(key, doc) if key

        render_callout_annotations(sourcecode, doc)
      end

      private

      def callout_key(sourcecode)
        attribute_value(attribute_value(sourcecode, :fmt_sourcecode), :dl)
      end

      # The dt carries the callout number, and the title ("Key") is the
      # dl's own name, which the list renderers leave to their container.
      def render_callout_key(key, doc)
        Array(key).each do |list|
          render_key_title(list, doc)
          @block_dispatcher.call(list, doc)
        end
      end

      def render_key_title(list, doc)
        name = attribute_value(list, :fmt_name) ||
          attribute_value(list, :name)
        return unless name

        para = Uniword::Builder::ParagraphBuilder.new
        style = @resolver.paragraph_style(:key_title)
        para.style = style if style
        @inline.render(name, para)
        doc << para
      end

      # The block's caption (fmt-name, else name) sits below the code in
      # the figure-title style, like other captioned blocks. Every
      # placement (clause, example, list, table cell) reaches this
      # renderer, so the caption is drawn here and nowhere else.
      def render_caption(sourcecode, doc)
        name = caption_node(sourcecode)
        return unless name

        para = Uniword::Builder::ParagraphBuilder.new
        style = @resolver.figure_title_style
        para.style = style if style
        @inline.render(name, para)
        doc << para
      end

      def caption_node(sourcecode)
        %i[fmt_name name].each do |attr|
          next unless sourcecode.class.attributes.key?(attr)

          node = sourcecode.public_send(attr)
          return node if node && !collect_all_text(node).to_s.strip.empty?
        end
        nil
      end

      def render_code_paragraph(sourcecode, doc)
        source = preferred_source(sourcecode)
        return unless source

        para = Uniword::Builder::ParagraphBuilder.new
        style = @resolver.paragraph_style(:sourcecode)
        para.style = style if style

        @inline.preserve_whitespace = true
        render_code_content(source, para,
                            unmapped_footnotes(sourcecode, source))
        @inline.preserve_whitespace = false

        doc << para
      end

      # isodoc copies a footnote in the code into fmt-sourcecode as a
      # direct <fn> child, but FmtSourcecodeElement maps no fn: the name
      # stays in element_order with no model object, and the footnote is
      # dropped. The semantic <body> maps fn, in the same order, so the
      # n-th fn of fmt-sourcecode is body.fn[n].
      def unmapped_footnotes(sourcecode, source)
        body = sourcecode.body if sourcecode.class.attributes.key?(:body)
        return [] if body.nil? || source.equal?(body)
        return [] unless body.class.attributes.key?(:fn)
        return [] if build_element_mapping(source)&.key?("fn")

        Array(body.fn).dup
      end

      # Prefer the structured fmt_sourcecode (which exposes spans and
      # callouts as model objects) over body (which captures everything
      # as a raw XML string, including escaped callout markup).
      def preferred_source(sourcecode)
        fmt = attribute_value(sourcecode, :fmt_sourcecode)
        return fmt if fmt
        if sourcecode.class.attributes.key?(:body) && sourcecode.body
          return sourcecode.body
        end

        sourcecode if sourcecode.class.attributes.key?(:content)
      end

      def render_code_content(source, para, footnotes)
        if !ordered?(source)
          render_plain_code(source, para)
        elsif footnotes.empty?
          render_ordered_code(source, para)
        else
          render_code_with_footnotes(source, para, footnotes)
        end
      end

      def render_ordered_code(source, para)
        each_ordered_element(source) do |type, obj|
          case type
          when :text then @inline.add_text(para, obj)
          when :element then render_code_element(obj, para)
          end
        end
      end

      # Walks element_order as each_ordered_element does, but an fn the
      # model does not map takes the next footnote from the body.
      def render_code_with_footnotes(source, para, footnotes)
        mapping = build_element_mapping(source)
        indices = Hash.new(0)
        source.element_order.each do |el|
          if el.text?
            @inline.add_text(para, el.text_content) if el.text_content
          elsif el.element?
            obj = ordered_child(source, mapping[el.name], indices)
            obj ||= footnotes.shift if el.name == "fn"
            render_code_element(obj, para) if obj
          end
        end
      end

      def ordered_child(source, attr_name, indices)
        return unless attr_name

        coll = source.public_send(attr_name)
        return coll unless coll.is_a?(Array)

        index = indices[attr_name]
        indices[attr_name] += 1
        coll[index]
      end

      def render_plain_code(source, para)
        text = source.text if source.class.attributes.key?(:text)
        text ||= source.content if source.class.attributes.key?(:content)
        @inline.add_text(para, text.to_s) if text && !text.to_s.empty?
      end

      def render_code_element(element, para)
        return if block_element?(element)

        @inline.dispatch_inline(element, para)
      end

      def block_element?(element)
        BLOCK_ELEMENT_TYPES.any? { |type| element.is_a?(type) }
      end

      def render_callout_annotations(sourcecode, doc)
        return unless sourcecode.class.attributes.key?(:callout_annotations)

        annotations = sourcecode.callout_annotations
        return if annotations.nil? || annotations.empty?

        Array(annotations).each do |annotation|
          render_annotation(annotation, doc)
        end
      end

      def render_annotation(annotation, doc)
        return unless annotation.class.attributes.key?(:p)

        Array(annotation.p).each do |p|
          para = Uniword::Builder::ParagraphBuilder.new
          style = annotation_style
          para.style = style if style
          @inline.render(p, para)
          doc << para
        end
      end

      def annotation_style
        @resolver.paragraph_style(:sourcecode)
      end
    end
  end
end
