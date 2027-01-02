# frozen_string_literal: true

require "base64"
require "date"
require "pathname"

module Metanorma
  module Document
    class Builder
      # Typed block construction, shared by source frontends and CoreModel callers.
      module Blocks
        private

        def block(parent, node, path)
          return if comment?(node)

          case node
          when CORE::StemBlock
            formula_block(parent, node, path)
          when CORE::QuoteBlock, CORE::ExampleBlock
            container_block(parent, node, path)
          when CORE::ParagraphBlock
            styled_paragraph_block(parent, node, path)
          when CORE::DefinitionList
            if key_block?(node)
              key_block(parent, node, path)
            else
              definition_list_block(parent, node, path)
            end
          when CORE::ListBlock
            if key_block?(node)
              key_block(parent, node, path)
            else
              list_block(parent, node, path)
            end
          when CORE::Table
            append(parent, "table", table(node, path))
          when CORE::Image
            image_block(parent, node, path)
            attach_figure_footnote(parent, node, path)
          when CORE::SourceBlock, CORE::ListingBlock
            sourcecode_block(parent, node, path)
          when CORE::LiteralBlock
            if listing_block?(node)
              sourcecode_block(parent, node, path, legacy_links: true)
            else
              literal_block(parent, node, path)
            end
          when CORE::PassBlock
            pass_block(parent, node, path)
          when CORE::OpenBlock
            # An open block without a rendering role is transparent: its
            # blocks stand in its place.
            Array(node.children).each_with_index do |child, i|
              block(parent, child, "#{path}/open/#{i}")
            end
          when CORE::ReviewerBlock, CORE::SidebarBlock
            reviewer_annotation(node, path)
          when CORE::AnnotationBlock
            note_block(parent, node, path)
          when CORE::Block
            case node.resolve_semantic_type
            when :paragraph
              append(parent, "p", paragraph(node, path))
            when :page_break
              page_break = C::EmptyElements::PageBreakElement.new
              orientation = node.attr("orientation").to_s
              page_break.orientation = orientation unless orientation.empty?
              append(parent, "pagebreak", page_break)
            else
              unsupported(node, path,
                          "block type #{node.resolve_semantic_type}")
            end
          else
            unsupported(node, path)
          end
        end

        # The legacy `[.source]` paragraph: a source citation whose target
        # is the cross reference it opens, and whose trailing comma text is
        # the modification. Legacy converter's paragraph dispatches a
        # source-role paragraph to termsource/1.
        def source_paragraph?(node)
          return false unless node.is_a?(CORE::ParagraphBlock)

          role = node.attr("role").to_s.split(/[\s,]+/)
          style = node.attr("style").to_s.strip
          role.include?("source") ||
            style.split("%").include?("source")
        end

        def source_paragraph_block(parent, node, path)
          source = source_element(node, "#{path}/source")
          return if source.nil?

          place_source(parent, source, path)
        end

        def source_element(node, path)
          children = Array(node.children)
          index = children.index do |child|
            !(child.is_a?(CORE::TextContent) &&
              child.text.to_s.strip.empty?)
          end
          reference = index && children[index]
          return nil unless reference.is_a?(CORE::CrossReferenceElement)
          return nil if external_source_reference?(reference)

          rest = children[(index + 1)..] || []
          modification_children = trim_source_children(rest)
          source = C::ReferenceElements::SourceElement.new(
            status: source_status(node, modification_children),
            type: source_type(node),
            origin: source_origin_model(reference),
          )
          unless modification_children.empty?
            source.modification = source_modification(
              modification_children, "#{path}/modification"
            )
          end
          source
        end

        def external_source_reference?(reference)
          reference.target.to_s.match?(%r{\A[a-z][a-z0-9+.-]*://}i) ||
            reference.target.to_s.start_with?("mailto:")
        end

        def source_status(node, modification_children)
          status = node.attr("status").to_s
          return status.downcase unless status.empty?

          modification_children.empty? ? "identical" : "modified"
        end

        def source_type(node)
          type = node.attr("type").to_s
          type.empty? ? "authoritative" : type.downcase
        end

        def trim_source_children(children)
          rest = Array(children).dup
          first = rest.first
          if first.is_a?(CORE::TextContent)
            text = first.text.to_s.sub(/\A\s*,\s*/, "")
            if text.empty?
              rest.shift
            else
              rest[0] = CORE::TextContent.new(text: text)
            end
          end
          rest.reject do |child|
            child.is_a?(CORE::TextContent) &&
              child.text.to_s.strip.empty?
          end
        end

        def source_modification(children, path)
          paragraph = paragraph(
            CORE::ParagraphBlock.new(children: children), path
          )
          C::ReferenceElements::SourceModification.new(p: [paragraph])
        end

        # The origin of a source citation: the citation target, the
        # text-derived locality stack, and any display text left after the
        # locality is read (legacy origin_cleanup / extract_localities).
        def source_origin_model(reference)
          target = reference.target.to_s
          origin = C::ReferenceElements::SourceOrigin.new(
            bibitemid: target,
            type: "inline",
            citeas: reference_citation(target).to_s,
          )
          text = source_reference_text(reference)
          unless text.empty?
            locality = Locality.parse(text)
            origin.locality_stack = locality.stacks unless locality.stacks.empty?
            unless locality.text.empty?
              display = C::Inline::DisplayTextElement.new
              OrderedChildren.attach_text(display, smart_text(locality.text))
              origin.display_text = display
            end
          end
          origin
        end

        # The reference arguments and display text of a cross reference as
        # the legacy locality parser sees them: named arguments become
        # `name=value` tokens ahead of the display text.
        def source_reference_text(reference)
          parts = Array(reference.reference_args).map do |arg|
            arg.name.to_s.empty? ? arg.value.to_s : "#{arg.name}=#{arg.value}"
          end
          unless parts.empty?
            parts = [parts.join(",")]
          end
          content = reference.content.to_s
          parts << content unless content.empty?
          parts.join(",")
        end

        # Source citations attach to their preceding block the way the
        # legacy cleanups attach them: tables absorb following sources
        # (table_cleanup), and flavors override for their own contexts.
        def place_source(parent, source, path)
          host = source_host(previous_block_child(parent))
          if host
            source.type = nil
            append(host, "source", source)
          else
            append(parent, "source", source)
          end
        end

        def source_host(previous)
          previous if previous.is_a?(C::Tables::TableBlock)
        end

        def previous_block_child(parent)
          entries = ordered_elements(parent)
          entries.reverse_each do |name, value|
            next if value.nil?
            next if name == "title" || name == "variant-title" ||
              name.start_with?("fmt-")

            return value
          end
          nil
        end

        # A paragraph carrying a block style: `[example]` and `[quote]` turn
        # an open paragraph into the styled container the legacy parser
        # renders, as Asciidoctor does.
        def styled_paragraph_block(parent, node, path)
          if source_paragraph?(node)
            return source_paragraph_block(parent, node, path)
          end
          return key_block(parent, node, path) if key_block?(node)

          style = node.attr("style").to_s.strip
          if note_style?(style)
            note_block(parent, note_paragraph_block(node, style), path)
          elsif style == "example"
            container_block(parent, styled_paragraph(node, CORE::ExampleBlock.new), path)
          elsif style == "quote"
            container_block(parent, styled_paragraph(node, CORE::QuoteBlock.new), path)
          else
            append(parent, "p", paragraph(node, path))
          end
        end

        NOTE_STYLES = %w[NOTE TIP WARNING CAUTION IMPORTANT].freeze

        def note_style?(style)
          NOTE_STYLES.include?(style.upcase)
        end

        # A `[NOTE]`-styled paragraph the CoreModel kept as a paragraph:
        # the legacy front end renders it as a note block.
        def note_paragraph_block(node, style)
          paragraph = node.dup
          paragraph.set_attr("style", "")
          annotation = CORE::AnnotationBlock.new(
            annotation_type: style.upcase,
            source_line: node.source_line,
            content: node.content,
            children: [paragraph],
          )
          unless node.id.to_s.empty?
            annotation.id = node.id
            paragraph.id = nil
          end
          keep = node.attr("keep-separate")
          annotation.set_attr("keep-separate", keep.to_s) unless keep.to_s.empty?
          annotation
        end

        def styled_paragraph(node, wrapper)
          wrapper.id = node.id unless node.id.to_s.empty?
          wrapper.title = node.title if node.title
          wrapper.children = Array(node.children)
          wrapper.content = node.content
          wrapper.lines = Array(node.lines)
          wrapper
        end

        def formula_block(parent, node, path)
          stem = stem_element(node, "true", path)
          formula = block_identity(
            C::AncillaryBlocks::FormulaBlock.new(stem: stem), node, path,
          )
          formula.unnumbered = true if node.attr("unnumbered").to_s == "true"
          subsequence = node.attr("subsequence").to_s
          formula.subsequence = subsequence unless subsequence.empty?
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
          formula = block_identity(
            C::AncillaryBlocks::FormulaBlock.new(
              stem: stem_element(stem_block, "true", path),
            ),
            node, path,
          )
          formula.unnumbered = true if node.attr("unnumbered").to_s == "true"
          subsequence = node.attr("subsequence").to_s
          formula.subsequence = subsequence unless subsequence.empty?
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

        # A `....` literal block: the legacy front end wraps it in a figure
        # carrying the block title as its name and the literal as a `<pre>`
        # child (Standoc::Blocks#literal). Inside a table cell an untitled
        # literal stays a bare `<pre>`: the figure wrapper there is a
        # phantom (metanorma#1616).
        def literal_block(parent, node, path)
          text = node.content || Array(node.lines).join("\n")
          title = title_text(node.title) if node.title
          if parent.is_a?(C::Tables::TableCell) && (title.nil? || title.empty?)
            literal = block_identity(
              C::AncillaryBlocks::LiteralBlock.new(alt: node.attr("alt")),
              node, path,
            )
            append(literal, "#text", text) unless text.to_s.empty?
            return append(parent, "pre", literal)
          end

          figure = block_identity(C::AncillaryBlocks::FigureBlock.new, node, path)
          unless title.nil? || title.empty?
            figure.name = [C::Inline::NameWithIdElement.new(
              id: "_#{Metanorma::Utils.random_uuid}", text: title,
            )]
          end
          literal = C::AncillaryBlocks::LiteralBlock.new(
            id: block_id("#{path}/pre"), alt: node.attr("alt"),
          )
          append(literal, "#text", text) unless text.to_s.empty?
          append(figure, "pre", literal)
          append(parent, "figure", figure)
        end

        # The element children of a built model node in serialization order:
        # the recorded element_order entries, then the values assigned
        # directly (which are never recorded) placed in mapping-declaration
        # order, as the serializer's order reconciliation places them.
        def ordered_elements(node)
          rules = node.class.mappings_for(:xml).elements.select(&:to)
          by_name = rules.to_h { |rule| [rule.name.to_s, rule] }
          position = rules.each_with_index.to_h { |rule, index| [rule, index] }
          counts = Hash.new(0)
          resolved = Array(node.element_order).filter_map do |entry|
            next unless entry.respond_to?(:element?) && entry.element?

            rule = by_name[entry.name.to_s] or next
            definition = node.class.attributes[rule.to]
            value = node.public_send(rule.to)
            if definition&.collection?
              values = Array(value)
              index = counts[rule]
              counts[rule] += 1
              value = values[index]
            else
              next if counts[rule].positive?

              counts[rule] += 1
            end
            [rule, value] unless value.nil?
          end
          rules.each_with_index do |rule, index|
            definition = node.class.attributes[rule.to]
            value = node.public_send(rule.to)
            values = definition&.collection? ? Array(value) : [value].compact
            (values[counts[rule]..] || []).each do |item|
              own = resolved.rindex { |r, _| r.equal?(rule) }
              at = own ? own + 1 : (resolved.index do |r, _|
                position[r] > index
              end || resolved.length)
              resolved.insert(at, [rule, item])
            end
          end
          resolved.map { |rule, value| [rule.name.to_s, value] }
        end

        # The element children a legacy subfigure_cleanup admits beside
        # figures in an example (Cleanup::Block#subfigure_cleanup).
        SUBFIGURE_CHILDREN = %w[name figure index note key].freeze

        # Legacy subfigure_cleanup: an example whose element children are
        # all name, figure, index, note or key, and which holds at least one
        # figure, becomes a figure.
        def subfigure_cleanup(example)
          return nil unless example.is_a?(C::AncillaryBlocks::ExampleBlock)

          names = ordered_elements(example).map(&:first).uniq
          return nil unless names.include?("figure")
          return nil unless (names - SUBFIGURE_CHILDREN).empty?

          figure = C::AncillaryBlocks::FigureBlock.new(
            id: example.id, anchor: example.anchor, semx_id: example.semx_id,
            autonum: example.autonum, unnumbered: example.unnumbered,
            subsequence: example.subsequence,
          )
          ordered_elements(example).each do |name, child|
            append(figure, name, child)
          end
          figure
        end

        # Legacy single_subfigure_cleanup: a figure carrying a single
        # subfigure is replaced by that subfigure's children.
        def single_subfigure_cleanup(figure)
          return figure unless figure.is_a?(C::AncillaryBlocks::FigureBlock)

          subfigures = Array(figure.figure)
          return figure unless subfigures.size == 1

          inner = subfigures.first

          result = C::AncillaryBlocks::FigureBlock.new(
            id: figure.id, anchor: figure.anchor, semx_id: figure.semx_id,
            autonum: figure.autonum, unnumbered: figure.unnumbered,
            subsequence: figure.subsequence, number: figure.number,
            figure_class: figure.figure_class, source: figure.source,
            align: figure.align, height: figure.height, width: figure.width,
            displayorder: figure.displayorder,
          )
          ordered_elements(figure).each do |name, child|
            if name == "figure" && child.equal?(inner)
              ordered_elements(inner).each { |n, c| append(result, n, c) }
            else
              append(result, name, child)
            end
          end
          result
        end

        # The `[quote, attribution, citation]` attribute list: the author
        # and the cited work the quote block carries.
        def apply_quote_metadata(quote, node)
          author, citation = quote_attributes(node)
          source = quote_source(citation)
          append(quote, "source", source) if source
          unless author.to_s.empty?
            append(quote, "author",
                   C::MultiParagraph::QuoteAuthorElement.new(text: author))
          end
        end

        def quote_attributes(node)
          positional = Array(node.element_attributes).select do |attr|
            attr.name.to_s == "positional"
          end.map { |attr| attr.value.to_s.strip }
          author = node.attribution.to_s
          author = positional[0].to_s if author.empty? && positional[0]
          citation = positional[1]
          if citation.nil? && !node.language.to_s.empty? &&
              node.language.to_s != author
            citation = node.language.to_s
          end
          [author, citation]
        end

        def quote_source(citation)
          text = citation.to_s.strip
          return nil if text.empty?

          text = text[1..-2] if text.length >= 2 &&
            (text.start_with?('"') && text.end_with?('"') ||
             text.start_with?("'") && text.end_with?("'"))
          target, locality_text = text.split(",", 2)
          target = target.to_s.strip
          return nil if target.empty?

          source = C::ReferenceElements::ReferenceToCitationElement.new
          source.type = "inline"
          source.bibitemid = target
          source.citeas = reference_citation(target).to_s
          locality = Locality.parse(locality_text.to_s.strip)
          source.locality_stack = locality.stacks unless locality.stacks.empty?
          source
        end

        def container_block(parent, node, path)
          if node.is_a?(CORE::ExampleBlock) && pseudocode_block?(node)
            return pseudocode_block(parent, node, path)
          end
          tag, result = container_contents(node, path)
          if result.is_a?(C::AncillaryBlocks::ExampleBlock) &&
              svgmap_block?(node) && Array(result.figure).any?
            append(parent, "svgmap", svgmap_from_example(result, path))
            return
          end
          if result.is_a?(C::AncillaryBlocks::ExampleBlock) &&
             (figure = subfigure_cleanup(result))
            result = single_subfigure_cleanup(figure)
            tag = "figure"
          elsif result.is_a?(C::AncillaryBlocks::FigureBlock)
            result = single_subfigure_cleanup(result)
          end
          append(parent, tag, result)
        end

        def container_contents(node, path)
          tag, klass = if node.is_a?(CORE::QuoteBlock)
                         ["quote", C::MultiParagraph::QuoteBlock]
                       else
                         ["example", C::AncillaryBlocks::ExampleBlock]
                       end
          result = block_identity(klass.new, node, path)
          if node.is_a?(CORE::ExampleBlock) &&
              !node.title.to_s.empty?
            result.name = [title_name_element(node.title, "#{path}/name")]
          end
          apply_quote_metadata(result, node) if node.is_a?(CORE::QuoteBlock)
          if result.is_a?(C::AncillaryBlocks::ExampleBlock)
            result.unnumbered = true if unnumbered_option?(node)
            collapsible = node.attr("collapsible").to_s
            result.collapsible = collapsible unless collapsible.empty?
          end
          children = Array(node.children)
          if children.empty? || children.all? do |c|
            c.is_a?(CORE::TextContent) || c.is_a?(CORE::InlineElement)
          end
            append(result, "p", paragraph(node, "#{path}/p", authored: false))
          else
            consumed = {}.compare_by_identity
            footnotes = figure_footnote_paragraphs(children, consumed)
            register_figure_footnotes(footnotes)
            children.each_with_index do |c, i|
              next if consumed[c]

              block(result, c, "#{path}/#{i}")
            end
          end
          [tag, result]
        end

        def svgmap_block?(node)
          return false unless node.is_a?(CORE::ExampleBlock)

          node.attr("role").to_s.split(/[\s,]+/).include?("svgmap") ||
            node.attr("style").to_s.split("%").include?("svgmap")
        end

        # The legacy svgmap cleanup: an example whose role is svgmap becomes
        # an svgmap wrapping its figure, with the example's title and anchor
        # moved onto the figure, and each list item's leading cross reference
        # paired with the ordinal that follows it as a target.
        def svgmap_from_example(example, path)
          figure = Array(example.figure).first
          svgmap = C::AncillaryBlocks::SvgmapElement.new(id: example.id)
          anchor = example.anchor.to_s
          figure.anchor = anchor if figure.anchor.to_s.empty? && !anchor.empty?
          if Array(figure.name).empty? && !Array(example.name).empty?
            figure.name = Array(example.name)
          end
          if example.unnumbered && !figure.unnumbered
            figure.unnumbered = true
          end
          if figure.subsequence.to_s.empty? && !example.subsequence.to_s.empty?
            figure.subsequence = example.subsequence
          end
          svgmap.figure = [figure]
          svgmap.target = svgmap_targets(example, path)
          svgmap
        end

        def svgmap_targets(example, path)
          lists = Array(example.ul) + Array(example.ol)
          lists.flat_map do |list|
            Array(list.listitem).filter_map do |item|
              svgmap_target(item)
            end
          end
        end

        def svgmap_target(item)
          sources = Array(item.paragraphs)
          sources = [item] if sources.empty?
          sources.each do |source|
            target = svgmap_target_element(source)
            next unless target

            entry = C::AncillaryBlocks::SvgTargetElement.new(
              href: svgmap_target_ordinal(source),
            )
            case target
            when C::Inline::ErefElement then entry.eref = target
            when C::Inline::XrefElement then entry.xref = target
            when C::Inline::LinkElement then entry.link = target
            else next
            end
            return entry
          end
          nil
        end

        def svgmap_target_element(source)
          [source.xref, source.eref, source.link].each do |value|
            entry = Array(value).first
            return entry if entry
          end
          nil
        end

        def svgmap_target_ordinal(source)
          text = if source.is_a?(C::Paragraphs::ParagraphBlock)
                   Array(source.text).join
                 elsif source.is_a?(C::Lists::ListItem)
                   Array(source.content_text).join
                 else
                   ""
                 end
          text.to_s.strip.sub(/\A[\s,;]+/, "")
        end

        def pseudocode_block?(node)
          node.attr("pseudocode").to_s == "true" ||
            node.attr("style").to_s.strip == "pseudocode" ||
            node.attr("role").to_s.split.include?("pseudocode")
        end

        def pseudocode_block(parent, node, path)
          result = block_identity(C::AncillaryBlocks::FigureBlock.new,
                                  node, path)
          result.figure_class = "pseudocode"
          result.unnumbered = true if node.attr("unnumbered").to_s == "true"
          title = title_text(node.title) if node.title
          unless title.nil? || title.empty?
            result.name = [C::Inline::NameWithIdElement.new(
              id: "_#{Metanorma::Utils.random_uuid}", text: title,
            )]
          end
          with_pseudocode do
            Array(node.children).each_with_index do |child, index|
              block(result, child, "#{path}/#{index}")
            end
          end
          append(parent, "figure", result)
        end

        def with_pseudocode
          @pseudocode_depth = @pseudocode_depth.to_i + 1
          yield
        ensure
          @pseudocode_depth = @pseudocode_depth.to_i - 1
        end

        def definition_list_block(parent, node, path)
          append(parent, "dl", definition_list_model(node, path))
        end

        def definition_list_model(node, path)
          list = block_identity(C::Lists::DefinitionList.new, node, path)
          Array(node.items).each_with_index do |item, i|
            terms = Array(item.terms)
            terms = [item.term] if terms.empty?
            terms.each_with_index do |term, j|
              dt = C::Lists::DtElement.new
              rich = j.zero? ? Array(item.term_children) : []
              if rich.empty?
                dt.content = [term]
              else
                with_smartquotes_state do
                  inline_content(dt, item, "#{path}/#{i}/dt/#{j}",
                                 children: rich)
                end
              end
              if @in_definitions
                dt.id = "_#{Metanorma::Utils.random_uuid}"
                dt.anchor = unique_anchor("symbol", term)
              end
              append(list, "dt", dt)
            end
            dd = C::Lists::DdElement.new(id: id(item, "#{path}/#{i}/dd"))
            definitions = Array(item.definitions)
            if definitions.empty? && !Array(item.definition_children).empty?
              definitions = [""]
            end
            definitions.each_with_index do |text, j|
              append(dd, "p",
                     paragraph(definition_paragraph(item, text, j),
                               "#{path}/#{i}/#{j}", authored: false))
            end
            block(dd, item.nested, "#{path}/#{i}/nested") if item.nested
            Array(item.attached_children).each_with_index do |child, j|
              block(dd, child, "#{path}/#{i}/attached/#{j}")
            end
            append(list, "dd", dd)
          end
          list
        end

        # A `[%key]` block: the legacy key cleanup wraps the keyed block in
        # a <key> element; a key immediately after a figure, table or
        # formula is moved into that block, and otherwise stands in place.
        def key_block?(node)
          node.attr("key").to_s == "true"
        end

        def key_block(parent, node, path)
          target = containing_key_target(parent)
          unless target || key_container?(parent)
            return key_content_block(parent, node, path)
          end

          key = C::AncillaryBlocks::KeyElement.new
          case node
          when CORE::DefinitionList
            key.dl = definition_list_model(node, path)
          when CORE::ListBlock
            key.dl = definition_list_from_list(node, path)
          when CORE::ParagraphBlock
            key.p = [paragraph(node, path)]
          else
            unsupported(node, path, "key block")
          end
          if target
            target.key = key
          else
            append(parent, "key", key)
          end
        end

        # A `where` list authored as an unordered list of definitions
        # (`* stem:[x] is the ...`): carries the same definition list the
        # `dt:: dd` form yields, splitting each item at its `is`/`are`.
        def definition_list_from_list(node, path)
          list = block_identity(C::Lists::DefinitionList.new, node, path)
          Array(node.items).each_with_index do |item, i|
            dt_children, dd_children = split_where_definition(item)
            dt = C::Lists::DtElement.new
            with_smartquotes_state do
              inline_content(dt, item, "#{path}/#{i}/dt",
                             children: dt_children)
            end
            append(list, "dt", dt)
            dd = C::Lists::DdElement.new(id: id(item, "#{path}/#{i}/dd"))
            append(dd, "p",
                   paragraph(CORE::ParagraphBlock.new,
                             "#{path}/#{i}/dd/p", authored: false,
                             children: dd_children))
            append(list, "dd", dd)
          end
          list
        end

        def split_where_definition(item)
          children = Array(item.children)
          last_inline = children.rindex do |child|
            !child.is_a?(CORE::TextContent)
          end
          if last_inline
            dt_children = children[0..last_inline]
            rest = children[(last_inline + 1)..] || []
            dd_children = where_definition_rest(rest)
          else
            first = children.first
            text = first.is_a?(CORE::TextContent) ? first.text.to_s : ""
            match = text.match(/\A(\s*\S+)(\s+.*)?\z/m)
            if match
              dt_children = [CORE::TextContent.new(text: match[1].strip)]
              rest = children[1..] || []
              dd_children = []
              unless match[2].to_s.empty?
                dd_children << CORE::TextContent.new(text: match[2].lstrip)
              end
              dd_children.concat(rest)
            else
              dt_children = children
              dd_children = []
            end
          end
          [dt_children, dd_children]
        end

        def where_definition_rest(children)
          rest = Array(children).dup
          if rest.first.is_a?(CORE::TextContent)
            text = rest.first.text.to_s.lstrip
            rest.shift
            return rest if text.empty?

            [CORE::TextContent.new(text: text), *rest]
          else
            rest
          end
        end

        # A key block with neither a keyed target nor a container that admits
        # a <key> child (a note, for instance, whose schema has no key
        # element): the key shorthand carries no target there, so the block
        # stands as its ordinary content, as the legacy Asciidoctor build
        # leaves it.
        def key_content_block(parent, node, path)
          case node
          when CORE::DefinitionList
            definition_list_block(parent, node, path)
          when CORE::ListBlock
            list_block(parent, node, path)
          when CORE::ParagraphBlock
            append(parent, "p", paragraph(node, path))
          else
            unsupported(node, path, "key block")
          end
        end

        def key_container?(parent)
          OrderedChildren.element_rules(parent.class).key?("key")
        end

        KEY_TARGETS = %w(figure table formula).freeze
        private_constant :KEY_TARGETS

        # The preceding sibling block a key belongs to, when it admits one.
        # A footnote-only paragraph between the block and its key is the
        # legacy figure footnote cleanup's input: it does not stand
        # between the figure and its key.
        def containing_key_target(parent)
          ordered_elements(parent).reverse_each do |name, target|
            next if footnote_paragraph?(name, target)

            return target if key_target?(name, target)
            return nil
          end
          nil
        end

        def key_target?(name, target)
          KEY_TARGETS.include?(name) &&
            target.class.attributes.key?(:key) &&
            !target.class.attributes[:key].collection?
        end

        def footnote_paragraph?(name, target)
          return false unless name == "p"
          return false unless target.class.attributes.key?(:fn)

          entries = ordered_elements(target)
          return false unless entries.size == 1 && entries.first.first == "fn"

          Array(target.text).all? { |run| run.to_s.strip.empty? }
        end

        # A definition item's body: the rich `definition_children` the
        # Ceradoc front end supplies carry the inline markup (stems, indexes,
        # links); the flattened `definitions` string is the fallback.
        def definition_paragraph(item, text, index)
          children = index.zero? ? Array(item.definition_children) : []
          CORE::ParagraphBlock.new(content: text, children: children)
        end

        def list_block(parent, node, path)
          ordered = node.marker_type == "ordered"
          unless %w[ordered unordered].include?(node.marker_type)
            unsupported(node, path, "list type #{node.marker_type}")
          end
          list_class = ordered ? C::Lists::OrderedList : C::Lists::UnorderedList
          list = block_identity(list_class.new, node, path)
          anchor = block_style_anchor(node)
          list.anchor ||= anchor if anchor
          apply_list_attributes(list, node)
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
            after_blocks = []
            blocks.each_with_index do |child, j|
              if child.attr("list-intervening").to_s == "true"
                after_blocks << child
              else
                block(li, child, "#{at}/blocks/#{j}")
              end
            end
            block(li, item.nested_list, "#{at}/nested") if item.nested_list
            append(list, "li", li)
            after_blocks.each_with_index do |child, j|
              block(list, child, "#{at}/after/#{j}")
            end
          end
          append(parent, ordered ? "ol" : "ul", list)
        end

        # The ordered-list styles the legacy front end renames
        # (converter/lists.rb olist_style); any other declared style is the
        # type as written.
        ORDERED_LIST_STYLES = {
          "loweralpha" => "alphabet", "lowerroman" => "roman",
          "upperroman" => "roman_upper", "upperalpha" => "alphabet_upper",
        }.freeze

        # The ordered-list type a default (unstyled) list carries: the
        # legacy converter's Asciidoctor style for an ordered list. ISO's
        # cleanup removes the type unless the author declared one.
        def ordered_list_default_type
          "arabic"
        end

        # The list types that suppress list markers (metanorma-pdfa#103):
        # `nobullet` from the `.nobullet` role, `no-bullet` from the
        # `options="no-bullet"` attribute or `%no-bullet` option, and `none`
        # from the AsciiDoc `[none]` list style.
        BULLETLESS_LIST_TYPES = %w(nobullet no-bullet none).freeze

        # A list's block attributes (converter/lists.rb ol_attrs): the
        # positional list style is the `type` (an unstyled ordered list
        # carries none), the `.role`/`#id.role` positional shorthand or a
        # `role` attribute the `class`, and `start` the starting number.
        # A bulletless list directive (`.nobullet`, `.no-bullet`,
        # `options="no-bullet"`, `%no-bullet`, `[none]`, `type="none"`)
        # applies to both list kinds and sets the semantic `type` the
        # renderers read to suppress the list markers.
        def apply_list_attributes(list, node)
          roles = list_roles(node)
          bulletless = list_bulletless_type(node)
          if list.is_a?(C::Lists::OrderedList)
            list.type = bulletless || ordered_list_type(node)
            list.class_attr = roles.join(" ") unless roles.empty?
            start = node.attr("start") || node.start
            list.start = start.to_s unless start.to_s.empty?
          elsif bulletless
            list.type = bulletless
          end
        end

        # The `.role`/`#id.role` positional shorthand and the `role`
        # attribute, as the list's custom classes (the bulletless role
        # tokens belong to the list type, not the class).
        def list_roles(node)
          roles = node.attr("role").to_s.split
          style = node.attr("style").to_s.strip
          if style.start_with?(".", "#")
            roles = style.split(".").reject do |token|
              token.empty? || token.start_with?("#")
            end + roles
          end
          roles.reject { |role| BULLETLESS_LIST_TYPES.include?(role) }.uniq
        end

        def ordered_list_type(node)
          style = node.attr("style").to_s.strip
          return nil if style.start_with?(".", "#")

          if !style.empty?
            ORDERED_LIST_STYLES.fetch(style, style)
          elsif (marker_type = ordered_list_type_from_marker(node))
            marker_type
          else
            ordered_list_default_type
          end
        end

        # A list suppression directive on the block attributes: a
        # bulletless role or style, the `options` attribute or the
        # `%option` shorthand, or an explicit `type` attribute.
        def list_bulletless_type(node)
          roles = node.attr("role").to_s.split
          style = node.attr("style").to_s.strip
          style_tokens = if style.start_with?(".", "#")
                           style.split(".").reject do |token|
                             token.empty? || token.start_with?("#")
                           end
                         else
                           [style]
                         end
          options = node.attr("options").to_s.split(/[\s,]+/)
          options += BULLETLESS_LIST_TYPES.select do |type|
            node.attr(type).to_s == "true"
          end
          (roles + style_tokens + options + [node.attr("type").to_s])
            .find { |token| BULLETLESS_LIST_TYPES.include?(token) }
        end

        # The id of a `[#id...]` block attribute shorthand: the CoreModel
        # keeps the positional shorthand as the block's `style` attribute,
        # and the legacy parser makes its id the block's anchor.
        def block_style_anchor(node)
          token = node.attr("style").to_s.strip.split(".")
            .find { |part| part.start_with?("#") }
          id = token&.delete_prefix("#")
          id unless id.nil? || id.empty?
        end

        # The implied ordered-list style of an AsciiDoc marker (`.` arabic,
        # `..` loweralpha, `...` lowerroman, ...).
        # The ordered-list type of an authored marker: the dotted marker
        # depths and explicit numbering Asciidoctor recognizes (`1.`,
        # `a.`, `A.`, `i)`, `I)`), so lettered and roman lists keep their
        # label alphabet.
        def ordered_list_type_from_marker(node)
          marker = Array(node.items).first&.marker.to_s.strip
          case marker
          when "..." then "roman"
          when ".." then "alphabet"
          when "...." then "alphabet_upper"
          when "....." then "roman_upper"
          when ".", /\A\d+[.)]\z/ then "arabic"
          when /\A[a-z]\.\z/ then "alphabet"
          when /\A[A-Z]\.\z/ then "alphabet_upper"
          when /\A[ivx]+\)\z/ then "roman"
          when /\A[IVX]+\)\z/ then "roman_upper"
          when /\A[a-z]\)\z/ then "alphabet"
          when /\A[A-Z]\)\z/ then "alphabet_upper"
          end
        end

        def inline_child?(node)
          node.is_a?(CORE::TextContent) || node.is_a?(CORE::InlineElement) ||
            (node.is_a?(CORE::Image) && node.inline)
        end

        def image_block(parent, node, path)
          if node.link || node.float || node.role
            unsupported(node, path,
                        "linked, floating or styled image")
          end
          source = image_source(node)
          media_type = image_type(source)
          inline = svg_inline_content(
            source, @node&.attr("docdir") || Dir.pwd,
          )
          alt = image_alt(node)
          image = C::IdElements::Image.new(id: block_id("#{path}/image"),
                                           source: image_uri(source, media_type),
                                           type: media_type,
                                           filename: source,
                                           alt: alt,
                                           title: image_title(node),
                                           width: node.width || "auto",
                                           height: node.height || "auto",
                                           inline_svg: inline)
          @inline_svg_images << image if inline.is_a?(String) && !inline.empty?
          figure = block_identity(
            C::AncillaryBlocks::FigureBlock.new(image: image), node, path,
          )
          figure.unnumbered = true if unnumbered_option?(node)
          anchor = block_style_anchor(node)
          figure.anchor ||= anchor if anchor
          figure.width = node.width unless node.width.to_s.empty?
          figure.height = node.height unless node.height.to_s.empty?
          caption = substitute_attributes(node.caption || node.title)
          unless caption.empty?
            figure.name = [title_name_element(caption, "#{path}/name")]
          end
          append(parent, "figure", figure)
        end

        # The alt text may arrive as the image field (positional, possibly
        # quoted) or as the macro's named attribute.
        def image_alt(node)
          value = node.alt
          value = node.attr("alt") if value.nil?
          return nil if value.nil?

          unquoted_alt(value)
        end

        # The image accessibility title (`titleattr`, metanorma-pdfa#194),
        # distinct from the caption: the image XML `title` attribute.
        def image_title(node)
          value = node.attr("titleattr")
          value.to_s.empty? ? nil : value
        end

        # The quoted form AsciiDoc allows in a block attribute value
        # (`[alt="..."]`) is not part of the alt text.
        def unquoted_alt(value)
          text = value.to_s
          return text if text.length < 2

          if (text.start_with?('"') && text.end_with?('"')) ||
              (text.start_with?("'") && text.end_with?("'"))
            text[1...-1]
          else
            text
          end
        end

        def register_figure_footnotes(footnotes)
          return if footnotes.empty?

          @figure_footnotes ||= {}.compare_by_identity
          @figure_footnotes.merge!(footnotes)
        end

        # The legacy figure cleanup moves a paragraph holding only
        # footnotes directly after a figure into the figure itself. The
        # paragraph is matched to the image before the block is built and
        # attached to the figure the flavor's image_block appended.
        def attach_figure_footnote(parent, node, path)
          paragraph = @figure_footnotes&.delete(node)
          return unless paragraph

          figure = last_appended_figure(parent)
          return unless figure

          with_footnote_scope(figure) do
            Array(paragraph.children).each_with_index do |child, i|
              inline(figure, child, "#{path}/fn/#{i}")
            end
          end
        end

        def last_appended_figure(parent)
          entry = Array(parent.element_order).reverse.find do |item|
            item.name.to_s == "figure"
          end or return nil
          rule = parent.class.mappings_for(:xml).elements.find do |mapping|
            mapping.name.to_s == "figure"
          end or return nil
          target = parent.public_send(rule.to)
          definition = parent.class.attributes[rule.to]
          definition&.collection? ? Array(target).last : target
        end

        # The legacy figure cleanup moves a paragraph holding only
        # footnotes directly after a figure into the figure itself.
        def figure_footnote_paragraphs(nodes, consumed)
          footnotes = {}.compare_by_identity
          Array(nodes).each_cons(2) do |image, following|
            next unless image.is_a?(CORE::Image)
            next unless figure_footnote_paragraph?(following)

            footnotes[image] = following
            consumed[following] = true
          end
          footnotes
        end

        def figure_footnote_paragraph?(node)
          return false unless node.is_a?(CORE::ParagraphBlock)

          children = Array(node.children)
          return false if children.empty? || !footnote_node?(children.first)

          children.none? do |child|
            child.is_a?(CORE::TextContent) &&
              child.text.to_s.match?(/[[:alpha:]]/)
          end
        end

        # A relative image target resolves under +imagesdir+, as
        # Asciidoctor does; the resolved path is normalized so a target
        # reaching outside imagesdir (e.g. the plugin's
        # ../_plantuml_images/<file>) comes back to its document-relative
        # path, as Asciidoctor's own image path normalization does. The image
        # cleanup that inlines the data URI reads the file from the resolved
        # path.
        def image_source(node)
          target = node.src.to_s
          imagesdir = @node&.attr("imagesdir")
          return target if target.empty? || imagesdir.nil? || imagesdir.empty?
          return target if target.start_with?("/", "data:") ||
            target.match?(/\A[a-z][a-z0-9+.-]*:/i)

          Pathname.new(File.join(imagesdir, target)).cleanpath.to_s
        end

        def image_type(source)
          key = source.to_s
          cache = (@image_type_cache ||= {})
          return cache[key] if cache.key?(key)

          cache[key] = MIME::Types.type_for(key).first.to_s
        end

        # The image source the semantic XML carries: the image is inlined as
        # a data URI unless `:data-uri-image:` is "false" (the legacy cleanup
        # default); SVG stays a path because its ids are deduplicated later.
        def image_uri(source, media_type)
          key = [source.to_s, media_type.to_s]
          cache = (@image_uri_cache ||= {})
          return cache[key] if cache.key?(key)

          cache[key] = image_uri_uncached(source, media_type)
        end

        def image_uri_uncached(source, media_type)
          return source if @node&.attr("data-uri-image") == "false"
          return source if media_type.to_s.include?("svg")
          return source if source.to_s.start_with?("data:")

          path = File.expand_path(source, @node&.attr("docdir") || Dir.pwd)
          return source unless File.file?(path)

          "data:#{media_type};base64,#{Base64.strict_encode64(File.binread(path))}"
        end

        # Inlining an SVG reads and validates the image file; the same
        # source repeats in a document (part 41 repeats one marker image on
        # every entity clause), so cache the result for one build.
        def svg_inline_content(source, localdir)
          key = [source.to_s, localdir.to_s]
          cache = (@svg_inline_cache ||= {})
          return cache[key] if cache.key?(key)

          cache[key] = SvgImages.inline_content(source, localdir)
        end

        def sourcecode_block(parent, node, path, legacy_links: false)
          text = node.content || Array(node.lines).join("\n")
          text = protect_sourcecode_links(text.to_s) if legacy_links
          lang = node.is_a?(CORE::SourceBlock) ? node.language : nil
          code = block_identity(
            C::AncillaryBlocks::SourcecodeBlock.new(lang: lang),
            node, path,
          )
          name = node.title.to_s
          unless name.empty?
            code.name = title_name_element(name, "#{path}/name")
          end
          code.linenums = "true" if sourcecode_linenums?(node)
          code.unnumbered = true if unnumbered_option?(node)
          keep = node.attr("keep-lines-together").to_s
          code.keep_lines_together = keep unless keep.empty?
          callouts = Array(node.callouts)
          if callouts.empty?
            body = C::AncillaryBlocks::SourcecodeBody.new
            if macros_substitution?(node) && text.to_s.include?("footnote:[")
              sourcecode_footnotes(body, node, text.to_s, path)
            elsif !text.to_s.empty?
              append(body, "#text", text.to_s)
            end
            code.body = body
          else
            sourcecode_callouts(code, node, text, callouts, path)
          end
          append(parent, "sourcecode", code)
        end

        # `[listing]` style on a `....` literal block: AsciiDoc converts the
        # block to a listing block, which the legacy renderer emits as
        # sourcecode.
        def listing_block?(node)
          Array(node.element_attributes).any? do |attribute|
            value = attribute.value.to_s
            attribute.name.to_s == "style" && value == "listing" ||
              attribute.name.to_s == "positional" &&
                value.split(",").map(&:strip).include?("listing")
          end
        end

        # The legacy LinkProtectPreprocessor escapes bare URLs in every
        # input line before parsing; a listing block keeps those
        # `link:++...++[]` sequences as literal body text.
        def protect_sourcecode_links(text)
          text.to_s.lines.map do |line|
            ending = line[/\r?\n\z/].to_s
            body = ending.empty? ? line : line[0...-ending.length]
            "#{LinkProtect.escape_line(body)}#{ending}"
          end.join
        end

        # A listing with `subs="macros"` substitutes inline macros such as
        # `footnote:[...]` inside its text; the body then carries the
        # footnote elements between its text runs.
        def macros_substitution?(node)
          Array(node.element_attributes).any? do |attribute|
            attribute.name.to_s == "subs" ||
              attribute.value.to_s.gsub(/["']/, "")
                .split(/[,;\s]+/).include?("macros")
          end
        end

        def sourcecode_footnotes(body, node, text, path)
          position = 0
          index = 0
          while (start = text.index("footnote:[", position))
            content_start = start + "footnote:[".length
            finish = footnote_macro_end(text, content_start)
            unless finish
              tail = text[position..].to_s
              append(body, "#text", tail) unless tail.empty?
              return
            end
            segment = text[position...start]
            append(body, "#text", segment) unless segment.empty?
            content = text[content_start...finish].gsub(/\\([\[\]])/, '\1')
            footnote = CORE::InlineElement.new(format_type: "footnote",
                                               content: content)
            inline(body, footnote, "#{path}/fn#{index}")
            index += 1
            position = finish + 1
          end
          tail = text[position..].to_s
          append(body, "#text", tail) unless tail.empty?
        end

        def footnote_macro_end(text, start)
          index = start
          while index < text.length
            char = text[index]
            if char == "\\"
              index += 2
              next
            elsif char == "]"
              return index
            end
            index += 1
          end
          nil
        end

        def sourcecode_linenums?(node)
          return true if @node&.attr("source-linenums-option") == "true"

          Array(node.element_attributes).any? do |attribute|
            attribute.value.to_s.split(/[,\s]+/).include?("linenums")
          end
        end

        # A listing carrying callouts: the callout markers in the listing
        # text become <callout> references to the generated ids of the
        # <callout-annotation> elements that follow the body.
        CALL_OUT_MARKER = /<(\d+)>/.freeze

        def sourcecode_callouts(code, node, text, callouts, path)
          by_index = callouts.to_h { |callout| [callout.index.to_i, callout] }
          targets = callouts.to_h do |callout|
            [callout.index.to_i, "_#{Metanorma::Utils.random_uuid}"]
          end
          body = C::AncillaryBlocks::SourcecodeBody.new
          position = 0
          text.scan(CALL_OUT_MARKER) do
            match = Regexp.last_match
            index = match[1].to_i
            next unless by_index.key?(index)

            segment = text[position...match.begin(0)]
            append(body, "#text", segment) unless segment.empty?
            append(body, "callout",
                   C::ReferenceElements::Callout.new(
                     target_attr: targets[index], text: [index.to_s],
                   ))
            position = match.end(0)
          end
          tail = text[position..].to_s
          append(body, "#text", tail) unless tail.empty?
          code.body = body
          callouts.each do |callout|
            index = callout.index.to_i
            annotation = C::AncillaryBlocks::CalloutAnnotation.new(
              id: "_#{Metanorma::Utils.random_uuid}",
              anchor: targets[index],
            )
            paragraph_node = CORE::ParagraphBlock.new(
              children: [CORE::TextContent.new(text: callout.content.to_s)],
            )
            append(annotation, "p",
                   paragraph(paragraph_node, "#{path}/callout/#{index}",
                             authored: false))
            append(code, "callout-annotation", annotation)
          end
        end

        def note_block(parent, node, path)
          type = node.annotation_type.to_s.downcase
          unless type.empty? || type == "note"
            return admonition_block(parent, node, path, type)
          end
          hoist_admonition_anchor(node)
          note = block_identity(C::Blocks::NoteBlock.new, node, path)
          inlines, blocks = Array(node.children).partition { |c| inline_child?(c) }
          unless inlines.empty?
            append(note, "p",
                   paragraph(node, "#{path}/p", authored: false,
                                                children: inlines))
          end
          blocks.each_with_index do |child, i|
            block(note, child, "#{path}/blocks/#{i}")
          end
          destination = if node.attr("keep-separate").to_s == "true"
                          parent
                        else
                          note_parent(parent) || parent
                        end
          append(destination, "note", note)
        end

        # Ceradoc attaches an anchor written before a single-line `NOTE:`
        # admonition to the paragraph inside the annotation, while the
        # legacy front end anchors the note element itself.
        def hoist_admonition_anchor(node)
          return unless node.id.to_s.empty?

          paragraph = Array(node.children).find do |child|
            child.is_a?(CORE::ParagraphBlock) && !child.id.to_s.empty?
          end or return
          node.id = paragraph.id
          paragraph.id = nil
        end

        # A warning/caution/important/tip admonition block (the legacy
        # Asciidoctor admonition: `<admonition type="warning">`).
        def admonition_block(parent, node, path, type)
          type = "editorial" if type == "editor"
          hoist_admonition_anchor(node)
          admonition = block_identity(
            C::MultiParagraph::AdmonitionBlock.new(type: type), node, path,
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
        # out of the flow into the document's `<annotation-container>`. The
        # container and annotation models are the root's own (a flavor
        # may carry a wider annotation body than the shared Standoc one).
        def reviewer_annotation(node, path)
          container_type = @root.class.attributes[:annotation_container]&.type
          annotation_type = container_type&.attributes&.[](:annotations)&.type
          unless annotation_type.is_a?(Class)
            unsupported(node, path, "reviewer annotation")
          end

          container = (@root.annotation_container ||= container_type.new)
          annotation = annotation_type.new(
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
        # when that block admits notes (a paragraph, list, figure or formula),
        # or into a preceding table (the table note cleanup).
        NOTE_PARENTS = %w(p ol ul dl figure formula table).freeze

        def note_parent(parent)
          return nil if parent.class.name.include?("TableCell")

          entry = Array(parent.element_order).last or return nil
          name = entry.name.to_s
          return nil unless NOTE_PARENTS.include?(name)

          rule = parent.class.mappings_for(:xml).elements.find do |mapping|
            mapping.name.to_s == name
          end or return nil
          target = parent.public_send(rule.to)
          definition = parent.class.attributes[rule.to]
          definition&.collection? ? Array(target).last : target
        end
      end
    end
  end
end
