# frozen_string_literal: true

require "base64"
require "date"

module Metanorma
  module Document
    class Builder
      # Typed block construction, shared by source frontends and CoreModel callers.
      module Blocks
        private

        def block(parent, node, path)
          case node
          when CORE::StemBlock
            formula_block(parent, node, path)
          when CORE::QuoteBlock, CORE::ExampleBlock
            container_block(parent, node, path)
          when CORE::ParagraphBlock
            append(parent, "p", paragraph(node, path))
          when CORE::DefinitionList
            definition_list_block(parent, node, path)
          when CORE::ListBlock
            list_block(parent, node, path)
          when CORE::Table
            append(parent, "table", table(node, path))
          when CORE::Image
            image_block(parent, node, path)
          when CORE::SourceBlock, CORE::ListingBlock
            sourcecode_block(parent, node, path)
          when CORE::LiteralBlock
            literal_block(parent, node, path)
          when CORE::PassBlock
            pass_block(parent, node, path)
          when CORE::OpenBlock
            # An open block without a rendering role is transparent: its
            # blocks stand in its place.
            Array(node.children).each_with_index do |child, i|
              block(parent, child, "#{path}/open/#{i}")
            end
          when CORE::ReviewerBlock
            reviewer_annotation(node, path)
          when CORE::AnnotationBlock
            note_block(parent, node, path)
          when CORE::Block
            if node.resolve_semantic_type == :paragraph
              append(parent, "p", paragraph(node, path))
            else
              unsupported(node, path,
                          "block type #{node.resolve_semantic_type}")
            end
          else
            unsupported(node, path)
          end
        end

        def formula_block(parent, node, path)
          stem = stem_element(node, "true", path)
          formula = C::AncillaryBlocks::FormulaBlock.new(
            id: id(node, path), stem: stem,
          )
          formula.unnumbered = true if node.attr("unnumbered").to_s == "true"
          append(parent, "formula", formula)
        end

        # A `++++` pass block: a stem-styled pass block (`[stem]`,
        # `[stem%unnumbered]`) is a formula block in the notation the
        # source adapter restored as the block's `stem` attribute; any
        # other pass block is a passthrough in its `format` (metanorma
        # when untagged).
        def pass_block(parent, node, path)
          style = node.attr("stem").to_s
          return passthrough_block(parent, node, path) if style.empty?

          notation = %w[latex latexmath].include?(style) ? "latex" : "asciimath"
          stem_block = CORE::StemBlock.new(language: notation,
                                           content: node.content.to_s)
          formula = C::AncillaryBlocks::FormulaBlock.new(
            id: id(node, path), stem: stem_element(stem_block, "true", path),
          )
          formula.unnumbered = true if node.attr("unnumbered").to_s == "true"
          append(parent, "formula", formula)
        end

        # A `++++` passthrough block: the raw block content kept as a
        # passthrough, in the format the source adapter restored from the
        # block attribute list (metanorma when untagged).
        def passthrough_block(parent, node, path)
          formats = node.attr("format").to_s
          formats = "metanorma" if formats.empty?
          append(parent, "passthrough",
                 C::Blocks::Passthrough.new(
                   formats: formats,
                   content: node.content.to_s,
                 ))
        end

        # A `....` literal block: a `<pre>` holding the literal text, in a
        # container's literal_blocks collection (sections, paragraphs) or
        # as a figure's single pre child.
        def literal_block(parent, node, path)
          text = node.content || Array(node.lines).join("\n")
          literal = C::AncillaryBlocks::LiteralBlock.new(id: id(node, path))
          append(literal, "#text", text) unless text.to_s.empty?
          if parent.class.attributes.key?(:literal_blocks) ||
              parent.class.attributes.key?(:pre)
            append(parent, "pre", literal)
          else
            unsupported(node, path, "literal block in #{parent.class}")
          end
        end

        def container_block(parent, node, path)
          tag, klass = if node.is_a?(CORE::QuoteBlock)
                         ["quote", C::MultiParagraph::QuoteBlock]
                       else
                         ["example", C::AncillaryBlocks::ExampleBlock]
                       end
          result = klass.new(id: id(node, path))
          title = title_text(node.title) if node.title && node.is_a?(CORE::ExampleBlock)
          unless title.nil? || title.empty?
            result.name = [C::Inline::NameWithIdElement.new(
              id: "_#{Metanorma::Utils.random_uuid}", text: title,
            )]
          end
          result.author = C::MultiParagraph::QuoteAuthorElement.new(text: node.attribution) if node.is_a?(CORE::QuoteBlock) && node.attribution
          children = Array(node.children)
          if children.empty? || children.all? do |c|
            c.is_a?(CORE::TextContent) || c.is_a?(CORE::InlineElement)
          end
            append(result, "p", paragraph(node, "#{path}/p", authored: false))
          else
            children.each_with_index { |c, i| block(result, c, "#{path}/#{i}") }
          end
          append(parent, tag, result)
        end

        def definition_list_block(parent, node, path)
          list = C::Lists::DefinitionList.new(id: id(node, path))
          Array(node.items).each_with_index do |item, i|
            terms = Array(item.terms)
            terms = [item.term] if terms.empty?
            terms.each_with_index do |term, _j|
              dt = C::Lists::DtElement.new(content: [term])
              if @in_definitions
                dt.id = "_#{Metanorma::Utils.random_uuid}"
                dt.anchor = unique_anchor("symbol", term)
              end
              append(list, "dt", dt)
            end
            dd = C::Lists::DdElement.new(id: id(item, "#{path}/#{i}/dd"))
            Array(item.definitions).each_with_index do |text, j|
              append(dd, "p",
                     paragraph(CORE::ParagraphBlock.new(content: text), "#{path}/#{i}/#{j}"))
            end
            block(dd, item.nested, "#{path}/#{i}/nested") if item.nested
            Array(item.attached_children).each_with_index do |child, j|
              block(dd, child, "#{path}/#{i}/attached/#{j}")
            end
            append(list, "dd", dd)
          end
          append(parent, "dl", list)
        end

        def list_block(parent, node, path)
          ordered = node.marker_type == "ordered"
          unless %w[ordered unordered].include?(node.marker_type)
            unsupported(node, path, "list type #{node.marker_type}")
          end
          list_class = ordered ? C::Lists::OrderedList : C::Lists::UnorderedList
          list = list_class.new(id: id(node, path))
          list.type = "arabic" if ordered
          list.start = node.start.to_s if ordered && node.start
          Array(node.items).each_with_index do |item, i|
            at = "#{path}/items/#{i}"
            li = C::Lists::ListItem.new
            if item.id && !item.id.to_s.empty?
              li.id = "_#{Metanorma::Utils.random_uuid}"
              li.anchor = item.id
            end
            inlines, blocks = Array(item.children).partition do |child|
              inline_child?(child)
            end
            unless inlines.empty?
              append(li, "p",
                     paragraph(item, "#{at}/p", authored: false,
                                                children: inlines))
            end
            blocks.each_with_index { |child, j| block(li, child, "#{at}/blocks/#{j}") }
            block(li, item.nested_list, "#{at}/nested") if item.nested_list
            append(list, "li", li)
          end
          append(parent, ordered ? "ol" : "ul", list)
        end

        def inline_child?(node)
          node.is_a?(CORE::TextContent) || node.is_a?(CORE::InlineElement) ||
            node.is_a?(CORE::Image)
        end

        def image_block(parent, node, path)
          if node.link || node.float || node.role
            unsupported(node, path,
                        "linked, floating or styled image")
          end
          source = image_source(node)
          media_type = image_type(source)
          image = C::IdElements::Image.new(id: id(node, path),
                                           source: image_uri(source, media_type),
                                           type: media_type,
                                           filename: source, alt: node.alt,
                                           width: node.width || "auto",
                                           height: node.height || "auto")
          figure = C::AncillaryBlocks::FigureBlock.new(id: id(node, path),
                                                       image: image)
          caption = title_text(node.caption || node.title)
          unless caption.empty?
            figure.name = C::Inline::NameWithIdElement.new(
              id: "_#{Metanorma::Utils.random_uuid}", text: caption,
            )
          end
          append(parent, "figure", figure)
        end

        # A relative image target resolves under +imagesdir+, as
        # Asciidoctor does; the image cleanup that inlines the data URI
        # reads the file from the resolved path.
        def image_source(node)
          target = node.src.to_s
          imagesdir = @node&.attr("imagesdir")
          return target if target.empty? || imagesdir.nil? || imagesdir.empty?
          return target if target.start_with?("/", "data:") ||
            target.match?(/\A[a-z][a-z0-9+.-]*:/i)

          File.join(imagesdir, target)
        end

        def image_type(source)
          MIME::Types.type_for(source).first.to_s
        end

        # The image source the semantic XML carries: the image is inlined as
        # a data URI unless `:data-uri-image:` is "false" (the legacy cleanup
        # default); SVG stays a path because its ids are deduplicated later.
        def image_uri(source, media_type)
          return source if @node&.attr("data-uri-image") == "false"
          return source if media_type.to_s.include?("svg")
          return source if source.to_s.start_with?("data:")

          path = File.expand_path(source, @node&.attr("docdir") || Dir.pwd)
          return source unless File.file?(path)

          "data:#{media_type};base64,#{Base64.strict_encode64(File.binread(path))}"
        end

        def sourcecode_block(parent, node, path)
          unless Array(node.callouts).empty?
            unsupported(node, path,
                        "source callouts")
          end
          text = node.content || Array(node.lines).join("\n")
          code = C::AncillaryBlocks::SourcecodeBlock.new(id: id(node, path),
                                                         lang: node.language, content: text)
          name = title_text(node.title) if node.title
          unless name.nil? || name.empty?
            code.name = C::Inline::NameWithIdElement.new(
              id: "_#{Metanorma::Utils.random_uuid}", text: name,
            )
          end
          append(parent, "sourcecode", code)
        end

        def note_block(parent, node, path)
          type = node.annotation_type.to_s.downcase
          unless type.empty? || type == "note"
            return admonition_block(parent, node, path, type)
          end
          note = C::Blocks::NoteBlock.new(id: id(node, path))
          name = title_text(node.title) if node.title
          unless name.nil? || name.empty?
            note.name = [C::Inline::NameWithIdElement.new(
              id: "_#{Metanorma::Utils.random_uuid}", text: name,
            )]
          end
          inlines, blocks = Array(node.children).partition { |c| inline_child?(c) }
          unless inlines.empty?
            append(note, "p",
                   paragraph(node, "#{path}/p", authored: false,
                                                children: inlines))
          end
          blocks.each_with_index do |child, i|
            block(note, child, "#{path}/blocks/#{i}")
          end
          append(note_parent(parent) || parent, "note", note)
        end

        # A warning/caution/important/tip admonition block (the legacy
        # Asciidoctor admonition: `<admonition type="warning">`).
        def admonition_block(parent, node, path, type)
          type = "editorial" if type == "editor"
          admonition = C::MultiParagraph::AdmonitionBlock.new(
            id: id(node, path), type: type,
          )
          inlines, blocks = Array(node.children).partition { |c| inline_child?(c) }
          unless inlines.empty?
            append(admonition, "p",
                   paragraph(node, "#{path}/p", authored: false,
                                                children: inlines))
          end
          blocks.each_with_index do |child, i|
            block(admonition, child, "#{path}/blocks/#{i}")
          end
          append(parent, "admonition", admonition)
        end

        # A reviewer annotation block: the legacy sidebar annotation moves
        # out of the flow into the document's `<annotation-container>`.
        def reviewer_annotation(node, path)
          unless @root.class.attributes.key?(:annotation_container)
            unsupported(node, path, "reviewer annotation")
          end

          container = (@root.annotation_container ||=
                         ::Metanorma::Standoc::Document::AnnotationContainer.new)
          annotation = ::Metanorma::Standoc::Document::AnnotationContainer::
            Annotation.new(
              id: "_#{Metanorma::Utils.random_uuid}",
              reviewer: node.attr("reviewer") || node.attr("source") ||
                "(Unknown)",
              from: node.attr("from"),
              to: node.attr("to") || node.attr("from"),
              type: node.attr("type") || "review",
              date: annotation_date(node.attr("date")),
            )
          Array(node.children).each_with_index do |child, index|
            block(annotation, child, "#{path}/annotation/#{index}")
          end
          append(container, "annotation", annotation)
        end

        def annotation_date(value)
          date = value.to_s
          date = ::Date.today.iso8601 if date.empty?
          date.include?("T") ? date : "#{date}T00:00:00Z"
        end

        # The legacy annotation cleanup moves a note into its preceding block
        # when that block admits notes (a paragraph, list, figure or formula).
        NOTE_PARENTS = %w(p ol ul dl figure formula).freeze

        def note_parent(parent)
          return nil if parent.class.name.include?("TableCell")

          entry = Array(parent.element_order).last or return nil
          name = entry.name.to_s
          return nil unless NOTE_PARENTS.include?(name)

          rule = parent.class.mappings_for(:xml).elements.find do |mapping|
            mapping.name.to_s == name
          end or return nil
          Array(parent.public_send(rule.to)).last
        end
      end
    end
  end
end
