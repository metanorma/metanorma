# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Reverse
        # Builds Metanorma block models (lists, definition lists, tables,
        # figures, formulas, notes, examples, quotes, preformatted code)
        # from the typed sts-ruby models.
        #
        # Dispatch is by the typed STS class name, mirroring the forward
        # engine's BlockDispatcher; nested block content is appended onto
        # whatever container the caller supplies (a clause, a note, a
        # list item, a table cell).
        class BlockBuilder < Builder
          BLOCK_DISPATCH = {
            "List" => :dispatch_list,
            "DefList" => :dispatch_def_list,
            "TableWrap" => :dispatch_table,
            "Figure" => :dispatch_figure,
            "Fig" => :dispatch_figure,
            "DisplayFormula" => :dispatch_formula,
            "DispFormula" => :dispatch_formula,
            "NonNormativeNote" => :dispatch_note,
            "NormativeNote" => :dispatch_note,
            "NonNormativeExample" => :dispatch_example,
            "NormativeExample" => :dispatch_example,
            "DispQuote" => :dispatch_quote,
            "Preformat" => :dispatch_sourcecode,
          }.freeze

          # ---- Public dispatch hooks (overridable by subclasses) -------

          def dispatch(node)
            return nil unless node.is_a?(Lutaml::Model::Serializable)

            handler = block_dispatch[node.class.name.split("::").last]
            public_send(handler, node) if handler
          end

          def block_dispatch
            BLOCK_DISPATCH
          end

          def dispatch_list(node)
            list_kind_and_model(node)
          end

          def dispatch_def_list(node)
            [:definition_list, build_def_list(node)]
          end

          def dispatch_table(node)
            [:table, build_table(node)]
          end

          def dispatch_figure(node)
            [:figure, build_figure(node)]
          end

          def dispatch_formula(node)
            [:formula, build_formula(node)]
          end

          def dispatch_note(node)
            [:note, build_note(node)]
          end

          def dispatch_example(node)
            [:example, build_example(node)]
          end

          def dispatch_quote(node)
            [:quote, build_quote(node)]
          end

          def dispatch_sourcecode(node)
            [:sourcecode, build_sourcecode(node)]
          end

          # ---- Block builders -----------------------------------------

          def build_list(node, ordered: false)
            klass = ordered ? ordered_list_class : unordered_list_class
            klass.new do |list|
              apply_list_attributes(list, node, ordered)
              append_list_items(list, node)
            end
          end

          def build_def_list(node)
            Metanorma::Document::Components::Lists::DefinitionList.new do |dl|
              id = field(node, :id)
              dl.id = id if present?(id)
              adapter.children(node).each do |child|
                append_def_item(child, dl) if def_item?(child)
              end
            end
          end

          def build_table(node)
            Metanorma::Document::Components::Tables::TableBlock
              .new do |table_block|
                id = field(node, :id)
                table_block.id = id if present?(id)
                caption = caption_text_of(node)
                table_block.name name_element(caption) if present?(caption)
                table = list_of(field(node, :table)).first
                build_table_body(table, table_block) if table
              end
          end

          def build_figure(node)
            Metanorma::Document::Components::AncillaryBlocks::FigureBlock
              .new do |figure|
                apply_figure_attributes(figure, node)
                append_figure_paragraphs(figure, node)
              end
          end

          def build_formula(node)
            Metanorma::Document::Components::AncillaryBlocks::FormulaBlock
              .new do |formula|
                apply_formula_attributes(formula, node)
              end
          end

          def build_note(node)
            Metanorma::Document::Components::Blocks::NoteBlock.new do |note|
              id = field(node, :id)
              note.id = id if present?(id)
              append_children(node, note)
            end
          end

          def build_example(node)
            Metanorma::Document::Components::AncillaryBlocks::ExampleBlock
              .new do |example|
                id = field(node, :id)
                example.id = id if present?(id)
                append_children(node, example)
              end
          end

          def build_quote(node)
            Metanorma::Document::Components::MultiParagraph::QuoteBlock
              .new do |quote|
                id = field(node, :id)
                quote.id = id if present?(id)
                append_children(node, quote)
              end
          end

          def build_sourcecode(node)
            Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock
              .new do |code|
                apply_sourcecode_attributes(code, node)
              end
          end

          # A name element (table/figure/formula caption holder) built
          # from plain text.
          def name_element(text)
            Metanorma::Document::Components::Inline::NameWithIdElement
              .new do |name|
                name.text text
              end
          end

          private

          def list_kind_and_model(node)
            ordered = ordered_list_type?(field(node, :list_type))
            [
              ordered ? :ordered_list : :unordered_list,
              build_list(node, ordered: ordered),
            ]
          end

          def unordered_list_class
            Metanorma::Document::Components::Lists::UnorderedList
          end

          def ordered_list_class
            Metanorma::Document::Components::Lists::OrderedList
          end

          def ordered_list_type?(list_type)
            text = list_type.to_s.strip.downcase
            !text.empty? && text != "bullet"
          end

          def ordered_type(list_type)
            case list_type.to_s.strip.downcase
            when "arabic" then "arabic"
            when "alpha-lower", "alpha" then "alphabet"
            when "roman-lower", "roman" then "roman"
            end
          end

          def apply_list_attributes(list, node, ordered)
            id = field(node, :id)
            list.id = id if present?(id)
            return unless ordered

            mapped = ordered_type(field(node, :list_type))
            list.type = mapped if mapped
          end

          def append_list_items(list, node)
            adapter.children(node).each do |child|
              next unless list_item?(child)

              item = build_list_item(child)
              list.listitem item if item
            end
          end

          def list_item?(node)
            node.class.name.split("::").last == "ListItem"
          end

          def def_item?(node)
            node.class.name.split("::").last == "DefItem"
          end

          def build_list_item(node)
            Metanorma::Document::Components::Lists::ListItem.new do |item|
              id = field(node, :id)
              item.id = id if present?(id)
              adapter.children(node).each do |child|
                append_child(child, item)
              end
            end
          end

          def append_def_item(item, definition_list)
            term = field(item, :term)
            definition_list.dt dt_element(term) if term
            definition = field(item, :definition)
            paragraphs = definition_paragraphs(definition)
            return if paragraphs.empty?

            definition_list.dd dd_element(definition, paragraphs)
          end

          def definition_paragraphs(definition)
            list_of(field(definition, :paragraph))
              .filter_map { |para| inline_builder.paragraph(para) }
          end

          def dt_element(term)
            Metanorma::Document::Components::Lists::DtElement.new do |dt|
              inline_builder.walk(term, dt)
            end
          end

          def dd_element(definition, paragraphs)
            Metanorma::Document::Components::Lists::DdElement.new do |dd|
              id = field(definition, :id)
              dd.id = id if present?(id)
              paragraphs.each { |para| dd.p para }
            end
          end

          def build_table_body(table, table_block)
            append_table_part(table_block, field(table, :thead), :thead,
                              table_head_class)
            append_table_part(table_block, table_rows(table), :tbody,
                              table_body_class)
            append_table_part(table_block, field(table, :tfoot), :tfoot,
                              table_foot_class)
          end

          def table_head_class
            Metanorma::Document::Components::Tables::TableHeadSection
          end

          def table_body_class
            Metanorma::Document::Components::Tables::TableBodySection
          end

          def table_foot_class
            Metanorma::Document::Components::Tables::TableFootSection
          end

          def table_rows(table)
            body_rows = rows_of(field(table, :tbody))
            body_rows + list_of(field(table, :tr))
          end

          def append_table_part(table_block, source, slot, section_class)
            rows = rows_of(source)
            return if rows.empty?

            table_block.public_send(slot, table_section(section_class, rows))
          end

          def table_section(section_class, rows)
            section_class.new do |part|
              rows.each do |row|
                built = build_row(row)
                part.tr built if built
              end
            end
          end

          def rows_of(value)
            list_of(value).flat_map do |section|
              if section.class.name.split("::").last == "Tr"
                [section]
              else
                list_of(field(section, :tr))
              end
            end
          end

          def build_row(row)
            Metanorma::Document::Components::Tables::TextTableRow
              .new do |tr|
                id = field(row, :id)
                tr.id = id if present?(id)
                append_row_cells(tr, row)
              end
          end

          def append_row_cells(table_row, row)
            adapter.children(row).each do |cell|
              case cell.class.name.split("::").last
              when "Th" then table_row.th build_cell(cell, header: true)
              when "Td" then table_row.td build_cell(cell, header: false)
              end
            end
          end

          def build_cell(cell, header:)
            klass = header ? header_cell_class : text_cell_class
            klass.new do |target|
              apply_cell_attributes(target, cell)
              inline_builder.walk(cell, target)
            end
          end

          def header_cell_class
            Metanorma::Document::Components::Tables::HeaderTableCell
          end

          def text_cell_class
            Metanorma::Document::Components::Tables::TextTableCell
          end

          def apply_cell_attributes(target, cell)
            id = field(cell, :id)
            target.id = id if present?(id)
            apply_cell_span(target, cell, :colspan)
            apply_cell_span(target, cell, :rowspan)
          end

          def apply_cell_span(target, cell, attr)
            value = field(cell, attr)
            target.public_send("#{attr}=", value) if present?(value)
          end

          def apply_figure_attributes(figure, node)
            id = field(node, :id)
            figure.id = id if present?(id)
            caption = caption_text_of(node)
            figure.name name_element(caption) if present?(caption)
            build_figure_image(node, figure)
          end

          def append_figure_paragraphs(figure, node)
            list_of(field(node, :paragraph)).each do |para|
              block = inline_builder.paragraph(para)
              figure.p block if block
            end
          end

          def build_figure_image(node, figure)
            graphic = list_of(field(node, :graphic)).first
            return unless graphic

            href = field(graphic, :xlink_href) || field(graphic, :href)
            return unless present?(href)

            image = Metanorma::Document::Components::IdElements::Image
              .new do |img|
                img.source = href.to_s
              end
            figure.image image
          end

          def apply_formula_attributes(formula, node)
            id = field(node, :id)
            formula.id = id if present?(id)
            label_text = TextExtractor.text(field(node, :label)).strip
            formula.name name_element(label_text) unless label_text.empty?
            stem = formula_stem(node)
            formula.stem stem if stem
          end

          def formula_stem(node)
            math = field(node, :math)
            if math
              stem_with_math(math)
            else
              text = TextExtractor.text(node).strip
              text.empty? ? nil : stem_with_text(text)
            end
          end

          def stem_with_math(math)
            Metanorma::Document::Components::TextElements::StemElement
              .new do |stem|
                stem.stem_type = "MathML"
                stem.block_attr = "true"
                stem.math math
              end
          end

          def stem_with_text(text)
            Metanorma::Document::Components::TextElements::StemElement
              .new do |stem|
                stem.stem_type = "AsciiMath"
                stem.block_attr = "true"
                stem.asciimath asciimath_model(text)
              end
          end

          def asciimath_model(text)
            Metanorma::Document::Components::TextElements::Asciiml.new(
              value: text,
            )
          end

          def apply_sourcecode_attributes(code, node)
            id = field(node, :id)
            code.id = id if present?(id)
            language = field(node, :language)
            code.lang = language.to_s if present?(language)
            text = TextExtractor.text(node)
            code.content text unless text.empty?
          end

          def append_children(node, target)
            adapter.children(node).each do |child|
              append_child(child, target)
            end
          end

          def append_child(child, target)
            name = child.class.name.split("::").last
            return if name == "Label"

            if name == "Paragraph"
              append_paragraph(target, child)
            else
              append_dispatched(target, child)
            end
          end

          def append_paragraph(target, node)
            para = inline_builder.paragraph(node)
            append_block(target, para, :paragraph) if para
          end

          def append_dispatched(target, child)
            kind, model = dispatch(child)
            append_block(target, model, kind) if model && kind
          end

          def caption_text_of(node)
            caption = field(node, :caption)
            return text_of_caption(caption) if caption

            text = title_text(node)
            text.empty? ? label_text(node) : text
          end

          def title_text(node)
            TextExtractor.text(field(node, :title)).strip
          end

          def label_text(node)
            TextExtractor.text(field(node, :label)).strip
          end

          def text_of_caption(caption)
            text = title_text(caption)
            return text unless text.empty?

            text = caption_paragraph_text(caption)
            return text unless text.empty?

            TextExtractor.text(caption).strip
          end

          def caption_paragraph_text(caption)
            paragraphs = list_of(field(caption, :paragraphs)) +
              list_of(field(caption, :paragraph))
            paragraphs.map { |para| TextExtractor.text(para) }.join(" ").strip
          end
        end
      end
    end
  end
end
