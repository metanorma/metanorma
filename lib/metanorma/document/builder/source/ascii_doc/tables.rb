# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Table header cells the AsciiDoc CoreModel drops: the table's
          # `options=header` names the first row as a header row (the
          # CoreModel marks the first row of every table as a header row,
          # and a `%header` style option does not survive either), and a
          # cell's `h|` spec marks that cell as a header cell. Both are
          # read from the paired AsciiDoc parse model table.
          class Tables
            def self.apply(parsed, core)
              new.apply(parsed, core)
              core
            end

            def apply(parsed, core)
              source = collect_nodes(parsed, ::Ceradoc::AsciiDoc::Model::Table)
              target = collect_nodes(core, ::Ceradoc::CoreModel::Table)
              return if source.empty? || target.empty?

              Pairing.pair(source, target).each do |original, table|
                restore(original, table)
              end
            end

            private

            def collect_nodes(node, klass, seen = {}.compare_by_identity,
                              out = [])
              return out if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| collect_nodes(child, klass, seen, out) }
              elsif node.is_a?(Lutaml::Model::Serializable)
                out << node if node.is_a?(klass)
                WalkableAttributes.names(node.class).each do |name|
                  value = node.public_send(name)
                  collect_nodes(value, klass, seen, out) if
                    value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
                end
              end
              out
            end

            def restore(original, table)
              source_rows = Array(original.rows)
              target_rows = Array(table.rows)
              return unless source_rows.size == target_rows.size

              cols = named_attribute(original, "cols")
              unless cols.empty?
                table.cols = cols.split(",").map(&:strip)
              end
              headers = header_row_count(original)
              implicit = implicit_header_row?(source_rows)
              if headers.zero? && !noheader?(original) &&
                  (header_row?(original) || implicit)
                headers = 1
              end
              footers = footer_row_count(original)
              source_rows.zip(target_rows).each_with_index do |(row, core), i|
                core.header = i < headers
                core.set_attr("footer", "true") if i >= source_rows.size - footers
                restore_cells(row, core)
              end
              apply_column_specs(table, target_rows)
              drop_incomplete_trailing_row(table, target_rows)
            end

            # Asciidoctor's PSV table parser reads cells into rows of the
            # table's full width (columns held by a rowspan from an earlier
            # row count as filled); cells left over at the end of the table
            # (a trailing row shorter than the width) are dropped.
            def drop_incomplete_trailing_row(table, rows)
              return if rows.size < 2

              widths = table_row_widths(rows)
              width = widths.max.to_i
              return if width.zero? || widths.last == width

              table.rows = rows[0...-1]
            end

            def table_row_widths(rows)
              pending = []
              rows.map do |row|
                column = 0
                Array(row.cells).each do |cell|
                  column += 1 while pending[column].to_i.positive?
                  span = [cell.colspan.to_i, 1].max
                  rowspan = [cell.rowspan.to_i, 1].max
                  if rowspan > 1
                    span.times { |k| pending[column + k] = rowspan }
                  end
                  column += span
                end
                pending_width = pending.rindex { |n| n.to_i.positive? }.to_i + 1
                width = [column, pending_width].max
                pending = pending.map { |n| [n.to_i - 1, 0].max }
                width
              end
            end

            def header_row_count(table)
              named_attribute(table, "headerrows").to_i
            end

            def footer_row_count(table)
              count = named_attribute(table, "footerrows").to_i
              return count if count.positive?

              table_options(table).include?("footer") ? 1 : 0
            end

            def named_attribute(table, name)
              attr = Array(table.attrs&.named).find do |a|
                a.name.to_s == name
              end
              Array(attr&.value).map { |value| unquote(value) }.join(",")
            end

            def table_options(table)
              named_attribute(table, "options").split(/[,\s]+/) +
                Array(table.attrs&.positional).first&.value.to_s
                  .split("%")
            end

            def apply_column_specs(table, rows)
              columns = ::Metanorma::Document::Builder::TableColumns
                .parse(table.cols)
              return if columns.empty?

              rows.each do |row|
                column = 0
                Array(row.cells).each do |cell|
                  spec = columns[column]
                  apply_cell_column_spec(cell, spec, row) if spec
                  column += cell.colspan.to_i.positive? ?
                    cell.colspan.to_i : 1
                end
              end
            end

            def apply_cell_column_spec(cell, spec, row)
              header = cell.header || row.header || cell.style == "h"
              if !header && cell.style.to_s.empty? && spec.style
                cell.style = spec.style
              end
              if cell.alignment.to_s.empty? && spec.halign
                cell.alignment = spec.halign
              end
              if cell.vertical_alignment.to_s.empty? && spec.valign
                cell.vertical_alignment = spec.valign
              end
            end

            # AsciiDoc's implicit header row: a single-line first row
            # followed by a blank line (`header=true` on the parse model row
            # is the parser's all-header-cells guess, not this rule). A first
            # row that spans lines cancels the implicit header even when its
            # cells carry the h| spec, as Asciidoctor's table parser does.
            def single_line_row?(row)
              columns = Array(row.columns)
              return false if columns.empty?

              starts = columns.filter_map(&:source_line).uniq
              return false if starts.size > 1

              columns.all? do |column|
                Array(column.content).map(&:to_s).join.count("\n").zero?
              end
            end

            def implicit_header_row?(source_rows)
              return false if source_rows.size < 2
              return false unless single_line_row?(source_rows.first)

              first = source_row_lines(source_rows[0])
              second = source_row_lines(source_rows[1])
              return false if first.empty? || second.empty?

              second.min - first.max > 1
            end

            def source_row_lines(row)
              columns = Array(row.columns)
              starts = columns.filter_map(&:source_line)
              return [] if starts.empty?

              start = starts.min
              span = columns.map do |column|
                Array(column.content).map(&:to_s).join.count("\n")
              end.max.to_i
              [start, start + span]
            end

            def noheader?(table)
              table_options(table).include?("noheader")
            end

            def header_row?(table)
              attrs = table.attrs
              options = Array(attrs&.named).find do |attr|
                attr.name.to_s == "options"
              end
              values = Array(options&.value).map { |value| unquote(value) }
              style = Array(attrs&.positional).first&.value.to_s
              values.concat(style.split("%"))
              values.flat_map { |value| value.split(/[,\s]+/) }
                .include?("header")
            end

            def restore_cells(source_row, core_row)
              source_cells = Array(source_row.columns)
              core_cells = Array(core_row.cells)
              return unless source_cells.size == core_cells.size

              source_cells.zip(core_cells).each do |source, core|
                core.style = "h" if source.style.to_s == "h"
              end
            end

            def unquote(value)
              text = value.to_s
              return text[1...-1] if text.length >= 2 &&
                text.start_with?('"') && text.end_with?('"')

              text
            end
          end
        end
      end
    end
  end
end
