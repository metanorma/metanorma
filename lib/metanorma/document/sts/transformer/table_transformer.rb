# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Transformer
        class TableTransformer < Base
          # +opts+: provision-table overrides passed by
          # RequirementTransformer — the table-wrap id (the requirement's
          # anchor, what xrefs target), the mnconvert content-type /
          # specific-use vocabulary, and header-row bolding per the
          # guidelines' table-cell styling.
          def transform(source_table, id: nil, content_type: nil,
                        specific_use: nil, bold_header: false)
            attrs = {}
            attrs[:id] = id || source_id_of(source_table)
            id_generator.register_anchor(source_table, attrs[:id]) if attrs[:id]
            attrs[:content_type] = content_type if content_type
            attrs[:specific_use] = specific_use if specific_use
            label = table_label(source_table)
            attrs[:label] = label if label
            caption = table_caption(source_table)
            attrs[:caption] = caption if caption
            table = build_table(source_table, bold_header: bold_header)
            attrs[:table] = [table] if table
            ::Sts::TbxIsoTml::TableWrap.new(attrs)
          end

          # Requirement-tree note/example attributes visited in order.
          REQ_EXTRA_KINDS = %i[example note].freeze

          private

          def source_id_of(source_table)
            return nil unless source_table.id

            source_table.id
          end

          # "Table 2" from the presentation XML autonum attribute.
          def table_label(source_table)
            return nil unless source_table.autonum

            "Table #{source_table.autonum}"
          end

          # Provision-table captions prefer the fully-rendered fmt-name
          # (it carries the "Table N — Requirement M: …" composition);
          # data tables use the semantic <name>.
          def table_caption(source_table)
            text = nil
            if source_table.fmt_name
              text = RenderedTextExtractor.text_of(source_table.fmt_name)
            end
            if (text.nil? || text.empty?) && source_table.name
              text = RenderedTextExtractor.text_of(source_table.name)
            end
            return nil if text.nil? || text.empty?

            ::Sts::NisoSts::Caption.new(
              title: ::Sts::NisoSts::Title.new(content: [text.strip]),
            )
          end

          def build_table(source_table, bold_header: false)
            attrs = {}
            if source_table.thead
              attrs[:thead] = build_section(source_table.thead, ::Sts::TbxIsoTml::Thead, bold_header: bold_header)
            end
            if source_table.tbody
              attrs[:tbody] = build_section(source_table.tbody, ::Sts::TbxIsoTml::Tbody, bold_header: bold_header)
            end
            ::Sts::TbxIsoTml::Table.new(attrs)
          end

          def build_section(source_section, klass, bold_header: false)
            trs = Array(source_section.tr).map { |tr| build_tr(tr, bold_header: bold_header) }
            klass.new(tr: trs)
          end

          def build_tr(row, bold_header: false)
            th_cells = Array(row.th).map { |c| build_cell(c, ::Sts::TbxIsoTml::Th, bold: bold_header) }
            td_cells = Array(row.td).map { |c| build_cell(c, ::Sts::TbxIsoTml::Td) }
            attrs = {}
            attrs[:th] = th_cells if th_cells.any?
            attrs[:td] = td_cells if td_cells.any?
            ::Sts::TbxIsoTml::Tr.new(attrs)
          end

          def build_cell(cell, klass, bold: false)
            entries = cell_entries(cell)
            fns = cell_footnotes(cell)
            notes = cell_notes(cell)
            klass.new do |c|
              bold_text = ""
              entries.each do |kind, value|
                case kind
                when :text
                  # Header cells carry their text as <bold> (guidelines
                  # 6.3 table-cell styling); body cells keep bare text.
                  if bold
                    bold_text += value
                  else
                    c.content value
                  end
                when :inline_formula then c.inline_formula value
                when :monospace then c.monospace value
                when :bold then c.bold value
                when :italic then c.italic value
                when :image then c.inline_graphic inline_graphic(value)
                when :paragraph
                  paragraph = paragraph_transformer.with_blocks_emitted_by_caller(value) do
                    paragraph_transformer.transform(value)
                  end
                  c.paragraph paragraph if paragraph
                  # MN nests trailing notes/examples inside the cell
                  # paragraph's last <p>; the cell carries them as
                  # all-notes.class members.
                  if value.class.attributes.key?(:note)
                    Array(value.note).each do |n|
                      model = note_transformer.transform(n)
                      c.non_normative_note model if model
                    end
                  end
                  if value.class.attributes.key?(:example)
                    Array(value.example).each do |e|
                      model = note_transformer.transform(e)
                      c.non_normative_example model if model
                    end
                  end
                when :list
                  c.list list_transformer.transform(value)
                when :dl
                  c.def_list dl_transformer.transform(value)
                when :example
                  model = note_transformer.transform(value)
                  c.non_normative_example model if model
                when :note
                  cell_note(c, value)
                when :figure
                  Array(figure_transformer.transform(value)).each { |fig| c.fig fig }
                end
              end
              c.bold ::Sts::TbxIsoTml::Bold.new(value: [bold_text]) if bold && !bold_text.empty?
              fns.each { |fn| c.fn fn }
              notes.each do |kind, model|
                case kind
                when :note then c.non_normative_note model
                when :example then c.non_normative_example model
                end
              end
            end
          end

          def cell_note(cell, value)
            model = note_transformer.transform(value)
            cell.non_normative_note model if model
          end

          # Cell-level notes and examples (MN <td>/<th> children) carry
          # over as the STS all-notes.class members of the cell.
          def cell_notes(cell)
            notes = Array(cell.note).filter_map { |n| note_transformer.transform(n) }
            examples = Array(cell.example).filter_map { |e| note_transformer.transform(e) }
            notes.map { |n| [:note, n] } + examples.map { |e| [:example, e] }
          end

          # Extracts <fn> footnotes from the cell. MN table cells with
          # footnote:[...] in AsciiDoc produce an inline <fn> carrying
          # the footnote body (with paragraphs and math). STS preserves
          # the footnote as a sibling <fn> element inside the cell so
          # the renderer can show its content.
          def cell_footnotes(cell)
            cell.each_mixed_content.filter_map do |node|
              next if node.is_a?(String)
              next unless node.is_a?(Metanorma::Document::Components::Inline::FnElement)

              build_fn(node)
            end
          end

          def build_fn(fn_element)
            paragraphs = Array(fn_element.p).map { |p| build_fn_paragraph(p) }
            return nil if paragraphs.empty?

            attrs = { id: fn_element.id, paragraph: paragraphs }
            label = fn_label(fn_element)
            attrs[:label] = ::Sts::NisoSts::Label.new(content: [label]) if label
            ::Sts::NisoSts::Fn.new(attrs)
          end

          # Fn#p is typed as Sts::NisoSts::Paragraph (uses :text attr).
          # Our paragraph_transformer produces Sts::NisoSts::Paragraph.
          # Convert by extracting text — footnote bodies in MN table
          # cells drop inline math, so we accept text-only. The reference
          # letter is carried separately by the fn label.
          def build_fn_paragraph(mn_p)
            iso_p = paragraph_transformer.transform(mn_p)
            text = extract_paragraph_text(iso_p)
            ::Sts::NisoSts::Paragraph.new(text: [text])
          end

          def extract_paragraph_text(iso_paragraph)
            parts = []
            iso_paragraph.element_order.each do |entry|
              if entry.node_type == :text
                parts << entry.text_content.to_s
              elsif entry.node_type == :element && entry.name == "inline-formula"
                # Best-effort: extract any mi/mn/mo text from the math
                parts << extract_formula_text(iso_paragraph)
              end
            end
            parts.join.strip
          end

          def extract_formula_text(iso_paragraph)
            Array(iso_paragraph.inline_formula).map do |f|
              math = f.math
              next "" unless math

              extract_math_text(math.to_xml)
            end.join
          end

          # Strip comments and MathML/XML tags from a math element's
          # serialised XML so the parity validator compares only the
          # visible text. Comment stripping uses String#index (linear,
          # correct for multi-char terminators); tag stripping uses
          # simple non-nested character classes.
          def extract_math_text(math_xml)
            stripped = strip_xml_comments(math_xml.to_s)
            stripped
              .gsub(%r{</?\w+:[^>]*>}, " ")
              .gsub(/<\/?[^>]*>/, " ")
              .gsub(/\s+/, " ")
              .strip
          end

          # Removes every `<!-- ... -->` comment from +str+. Linear in
          # the input size; correct for comments containing `>` (which
          # the previous regex-based stripper would prematurely match).
          # An unterminated comment runs to end-of-string.
          def strip_xml_comments(str)
            result = +""
            pos = 0
            while (open_idx = str.index("<!--", pos))
              result << str[pos, open_idx - pos]
              close_idx = str.index("-->", open_idx + 4)
              break if close_idx.nil?

              pos = close_idx + 3
            end
            result << str[pos..] unless pos.nil? || pos >= str.length
            result
          end

          def fn_label(fn_element)
            ref = fn_element.reference
            ref.to_s unless ref.nil? || ref.to_s.empty?
          end

          # Walks the cell's mixed content in document order and produces
          # an array of [:text, String] | [:inline_formula, InlineFormula] |
          # [:monospace|:bold|:italic, model] tuples. The builder in
          # build_cell routes them to the correct typed collection on the
          # Td/Th model, preserving cross-type ordering via lutaml-model's
          # mixed_content element_order.
          def cell_entries(cell)
            entries = []
            current_text = nil
            flush = lambda do
              return if current_text.nil?

              entries << [:text, current_text]
              current_text = nil
            end

            walk_cell(cell) do |kind, node, text|
              case kind
              when :text
                current_text = (current_text || "") + text
              when :stem
                formula = build_inline_formula(node)
                if formula
                  flush.call
                  entries << [:inline_formula, formula]
                else
                  mirror_text = cell_mirror_text(node)
                  current_text = (current_text || "") + mirror_text if mirror_text && !mirror_text.empty?
                end
              when :monospace
                flush.call
                entries << [:monospace, ::Sts::NisoSts::Monospace.new(content: [text])]
              when :image
                next unless FigureTransformer.image_href(node)

                flush.call
                entries << [:image, node]
              when :bold
                flush.call
                entries << [:bold, ::Sts::TbxIsoTml::Bold.new(value: [text])]
              when :italic
                flush.call
                entries << [:italic, ::Sts::TbxIsoTml::Italic.new(value: [text])]
              when :paragraph, :list, :dl, :example, :note, :figure
                flush.call
                entries << [kind, node]
              end
            end
            flush.call
            entries
          end

          # Ordered block children of a whole-cell <semx> wrapper:
          # paragraphs, lists, then trailing notes/examples. Plain
          # attribute reads keep a fixed emission order — the rendered
          # cells sequence p*, list, example.
          def semx_block_entries(semx)
            entries = []
            %i[p ul ol].each do |attr|
              next unless semx.class.attributes.key?(attr)

              Array(semx.public_send(attr)).each do |block|
                entries << (attr == :p ? [:paragraph, block] : [:list, block])
              end
            end
            %i[example_child note_child].each do |attr|
              next unless semx.class.attributes.key?(attr)

              Array(semx.public_send(attr)).each do |block|
                entries << [attr == :example_child ? :example : :note, block]
              end
            end
            entries
          end

          # Notes/examples of a requirement tree nested inside a cell:
          # the requirement's direct examples plus its components'.
          def nested_requirement_extras(source_req)
            extras = []
            REQ_EXTRA_KINDS.each do |attr|
              next unless source_req.class.attributes.key?(attr)

              Array(source_req.public_send(attr)).each do |block|
                extras << [attr == :example ? :example : :note, block]
              end
            end
            return extras unless source_req.class.attributes.key?(:component)

            Array(source_req.component).each do |comp|
              next unless comp.is_a?(Lutaml::Model::Serializable)

              REQ_EXTRA_KINDS.each do |attr|
                next unless comp.class.attributes.key?(attr)

                Array(comp.public_send(attr)).each do |block|
                  extras << [attr == :example ? :example : :note, block]
                end
              end
            end
            extras
          end

          def walk_cell(cell)
            @cell_stem_mirrors = build_cell_stem_mirrors(cell)

            cell.each_mixed_content do |node|
              walk_cell_node(cell, node) { |*entry| yield(*entry) }
            end
          end

          def walk_cell_node(cell, node, &block)
            if node.is_a?(String)
              yield(:text, node, node)
              return
            end

            return if restated_in_cell?(cell, node)
            return if written_by_cell_notes?(cell, node)

            case node.class.name&.split("::")&.last
            # Deleted words are not content, and neither are index terms
            # or the source forms of rendered math.
            when "Del", "FmtStemElement", "AsciimathElement", "IndexElement"
              nil
            # Inserted words are content: their own text, spaces
            # included, walks like the cell's.
            when "Add"
              node.each_mixed_content do |child|
                walk_cell_node(cell, child, &block)
              end
            when "Image"
              yield(:image, node, nil)
            when "StemInlineElement", "StemBlockElement"
              yield(:stem, node, nil)
            when "TtElement", "MonospaceElement"
              yield(:monospace, node, RenderedTextExtractor.text_of(node))
            when "StrongRawElement", "StrongElement"
              yield(:bold, node, RenderedTextExtractor.text_of(node))
            when "EmRawElement", "EmElement"
              yield(:italic, node, RenderedTextExtractor.text_of(node))
              # Block children (provision-table cells carry paragraphs,
              # lists, definition lists): dispatched to typed slots, not
              # flattened to text. Notes/examples stay with cell_notes.
            when "ParagraphBlock", "ParagraphWithFootnote"
              yield(:paragraph, node, nil)
            when "UnorderedList", "OrderedList"
              yield(:list, node, nil)
            when "DefinitionList"
              yield(:dl, node, nil)
              # Provision-table cells wrap their whole content in one
              # <semx>; its block children dispatch through the same slots.
            when "SemxElement"
              blocks = semx_block_entries(node)
              if blocks.any?
                blocks.each { |kind, child| yield(kind, child, nil) }
              else
                text = RenderedTextExtractor.text_of(node)
                yield(:text, node, text) if text && !text.empty?
              end
              # Rendered cells may carry a nested requirement tree; its
              # components' notes/examples become cell-level notes/examples
              # (the STS cell model has no nested-table slot).
            when "RequirementModel", "RecommendationModel", "PermissionModel"
              nested_requirement_extras(node).each do |kind, child|
                yield(kind, child, nil)
              end
              # A figure in a table cell stays a figure (Td carries the
              # fig slot): flattened to text, its fmt-name and
              # fmt-xref-label captions would both repeat the label.
            when "FigureBlock"
              yield(:figure, node, nil)
            else
              text = RenderedTextExtractor.text_of(node)
              yield(:text, node, text) if text && !text.empty?
            end
          end

          # A note or example of the cell itself that #cell_notes writes
          # as a block, so its text is not repeated in the cell.
          def written_by_cell_notes?(cell, node)
            own = Array(cell.note) + Array(cell.example)
            own.any? { |block| block.equal?(node) } && note_transformer.emits?(node)
          end

          # A concept or date whose rendered form sits beside it in the
          # cell: printing both would repeat the words.
          def restated_in_cell?(cell, node)
            case node
            when Metanorma::Document::Components::Inline::ConceptElement
              Array(cell.fmt_concept).any?
            when Metanorma::Document::Components::Inline::DateElement
              Array(cell.fmt_date).any?
            else
              false
            end
          end

          def inline_graphic(image)
            ::Sts::NisoSts::InlineGraphic.new(
              xlink_href: FigureTransformer.image_href(image),
            )
          end

          def build_inline_formula(stem_node)
            mirror = @cell_stem_mirrors && @cell_stem_mirrors[stem_node.id]
            source = mirror || stem_node
            ::Metanorma::Document::Sts::MathmlBuilder.inline_formula_from_stem(
              source,
              klass: ::Sts::NisoSts::InlineFormula,
            )
          end

          def build_cell_stem_mirrors(cell)
            map = {}

            cell.each_mixed_content do |node|
              next unless node.is_a?(Metanorma::Document::Components::Inline::FmtStemElement)

              Array(node.semx).each do |semx|
                source = semx.source if semx.is_a?(Metanorma::Document::Components::Inline::SemxElement)
                map[source] = node if source && !source.empty?
              end
            end
            map
          end

          def cell_mirror_text(stem_node)
            mirror = @cell_stem_mirrors && @cell_stem_mirrors[stem_node.id]
            return nil unless mirror

            Array(mirror.semx).filter_map do |semx|
              next nil unless semx.is_a?(Metanorma::Document::Components::Inline::SemxElement)

              semx.text
            end.join
          rescue StandardError
            nil
          end
        end
      end
    end
  end
end
