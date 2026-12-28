# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Builds CoreModel tables from Metanorma table models.
      class Tables
        HANDLERS = {
          "Metanorma::Document::Components::Tables::" \
          "TableBlock" => :table,
        }.freeze

        ALIGNMENTS = %w[left center right].freeze
        VERTICAL_ALIGNMENTS = %w[top middle bottom].freeze

        PARAGRAPH_CLASS =
          Metanorma::Document::Components::Paragraphs::ParagraphBlock
        HEADER_CELL_CLASS =
          Metanorma::Document::Components::Tables::HeaderTableCell
        private_constant :PARAGRAPH_CLASS, :HEADER_CELL_CLASS

        def initialize(writer)
          @writer = writer
        end

        def handlers
          HANDLERS.transform_values { |name| method(name) }
        end

        def table(model)
          Ceradoc::CoreModel::Table.new(
            id: Fields.anchor_id(model),
            title: @writer.caption(model),
            rows: rows(model),
            cols: cols(model),
          )
        end

        private

        def rows(model)
          %i[thead tbody tfoot].flat_map do |part_name|
            part = Fields.fetch(model, part_name)
            part ? part_rows(part, part_name == :thead) : []
          end
        end

        def part_rows(part, header)
          Fields.array(part, :tr).map do |row|
            row_node(row, header)
          end
        end

        def row_node(row, header_row)
          cells = []
          Fields.each_child(row) do |child|
            cells << cell_node(child) unless child.is_a?(String)
          end
          Ceradoc::CoreModel::TableRow.new(cells: cells, header: header_row)
        end

        def cell_node(cell)
          content, style = cell_content(cell)
          Ceradoc::CoreModel::TableCell.new(
            id: Fields.anchor_id(cell), header: header_cell?(cell),
            children: content, style: style, **cell_format(cell)
          )
        end

        def cell_format(cell)
          {
            colspan: Fields.fetch(cell, :colspan),
            rowspan: Fields.fetch(cell, :rowspan),
            alignment: alignment(Fields.fetch(cell, :align)),
            vertical_alignment: vertical_alignment(Fields.fetch(cell, :valign)),
          }
        end

        def cell_content(cell)
          paragraphs = []
          inline = []
          Fields.each_child(cell) do |child|
            collect_cell_child(child, paragraphs, inline)
          end
          blocks = paragraphs.map(&:strip).reject(&:empty?).join("\n\n")
          return [inline, nil] if blocks.empty?

          [[Ceradoc::CoreModel::TextContent.new(text: blocks)], "asciidoc"]
        end

        def collect_cell_child(child, paragraphs, inline)
          if child.is_a?(String)
            inline << Ceradoc::CoreModel::TextContent.new(text: child)
          elsif child.is_a?(PARAGRAPH_CLASS)
            paragraphs << @writer.text_of(child)
          else
            inline << @writer.convert_inline(child)
          end
        end

        def header_cell?(cell)
          cell.is_a?(HEADER_CELL_CLASS)
        end

        def alignment(value)
          ALIGNMENTS.include?(value) ? value : nil
        end

        def vertical_alignment(value)
          VERTICAL_ALIGNMENTS.include?(value) ? value : nil
        end

        def cols(model)
          colgroup = Fields.fetch(model, :colgroup)
          return [] if colgroup.nil?

          Fields.array(colgroup, :col).filter_map do |col|
            width = Fields.fetch(col, :width)
            width.to_s unless width.to_s.empty?
          end
        end
      end
    end
  end
end
