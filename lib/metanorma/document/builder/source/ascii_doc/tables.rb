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
            def self.apply(parsed, core, source_texts: nil)
              new(source_texts).apply(parsed, core)
              core
            end

            def initialize(source_texts = nil)
              @source_lines = Array(source_texts).map { |text| text.to_s.lines }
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
              cols = named_attribute(original, "cols")
              unless cols.empty?
                table.cols = cols.split(",").map(&:strip)
              end
              columns = column_count(source_rows, table, original)
              if columns > 1 && !span_rows?(target_rows)
                source_rows = trim_incomplete_rows(source_rows, columns) do |row|
                  Array(row.columns).sum { |cell| [cell.colspan.to_i, 1].max }
                end
                trimmed = trim_incomplete_rows(target_rows, columns) do |row|
                  Array(row.cells).sum { |cell| [cell.colspan.to_i, 1].max }
                end
                if trimmed.size != target_rows.size
                  target_rows = trimmed
                  table.rows = target_rows
                end
              end
              if target_rows.size > source_rows.size &&
                  !span_rows?(target_rows)
                target_rows = target_rows.first(source_rows.size)
                table.rows = target_rows
              end
              return unless source_rows.size == target_rows.size

              headers = header_row_count(original)
              implicit = implicit_header_row?(source_rows)
              if headers.zero? && !noheader?(original) &&
                  (header_row?(original) || implicit ||
                   (header_cells_row?(source_rows.first) &&
                    single_line_row?(source_rows.first) &&
                    !row_continues?(source_rows.first,
                                    source_row_lines(source_rows.first).min)))
                headers = 1
              end
              footers = footer_row_count(original)
              source_rows.zip(target_rows).each_with_index do |(row, core), i|
                core.header = i < headers
                core.set_attr("footer", "true") if i >= source_rows.size - footers
                restore_cells(row, core)
              end
              columns = column_count(source_rows, table, original)
              recover_colspans(original, source_rows, target_rows)
              if span_rows?(target_rows) && columns > 1
                rows, positions = regrid_rows(target_rows, columns, headers,
                                              footers)
                table.rows = rows
                apply_column_specs(table, rows, positions)
                drop_incomplete_trailing_row(table, rows)
              else
                apply_column_specs(table, target_rows)
                drop_incomplete_trailing_row(table, target_rows)
              end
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

            def span_rows?(rows)
              rows.any? do |row|
                Array(row.cells).any? do |cell|
                  cell.colspan.to_i > 1 || cell.rowspan.to_i > 1
                end
              end
            end

            # AsciiDoc drops a trailing row whose cells do not fill the
            # table's columns (as an incomplete row at end of table).
            def trim_incomplete_rows(rows, columns)
              rows = Array(rows).dup
              while !rows.empty? && yield(rows.last) < columns
                rows.pop
              end
              rows
            end

            def column_count(source_rows, table, original)
              cols = Array(table.cols)
              widths = if cols.size == 1 &&
                  cols.first.to_s.match?(/\A\d+\z/)
                         cols.first.to_i
                       else
                         ::Metanorma::Document::Builder::TableColumns
                           .parse(cols).size
                       end
              cells = Array(original.rows).map do |row|
                Array(row.columns).sum { |cell| [cell.colspan.to_i, 1].max }
              end.max.to_i
              [widths, cells].max
            end

            # The parser drops the colspan of a combined `colspan.rowspan+`
            # cell specification (`3.3+|` yields only rowspan 3): read the
            # specified spans from the paired source text.
            def recover_colspans(original, source_rows, target_rows)
              source_cells = source_rows.flat_map { |row| Array(row.columns) }
              target_cells = target_rows.flat_map { |row| Array(row.cells) }
              return unless source_cells.size == target_cells.size

              tokens = table_span_tokens(original)
              return if tokens.empty?

              used = {}
              source_cells.zip(target_cells).each do |source, target|
                next unless source.rowspan.to_i > 1
                next if source.colspan.to_i > 1

                index = tokens.each_index.find do |i|
                  !used[i] && tokens[i][1] == source.rowspan.to_i
                end
                next unless index

                used[index] = true
                source.colspan = tokens[index][0]
                target.colspan = tokens[index][0]
              end
            end

            def table_span_tokens(original)
              rows = Array(original.rows)
              lines = rows.flat_map do |row|
                Array(row.columns).filter_map(&:source_line)
              end
              return [] if lines.empty?

              text = table_source_text(rows, lines)
              return [] unless text

              text.scan(/(\d+)\.(\d+)\+\|/).map do |colspan, rowspan|
                [colspan.to_i, rowspan.to_i]
              end
            end

            def table_source_text(rows, lines)
              min_line = lines.min
              max_line = lines.max
              markers = rows.first ? row_markers(rows.first) : []
              Array(@source_lines).each do |source_lines|
                next if source_lines.length < min_line

                row_line = source_lines[min_line - 1].to_s
                next unless row_line.include?("|")
                next unless markers.empty? ||
                  markers.any? { |marker| row_line.include?(marker) }

                start = opening_delimiter_line(source_lines, min_line)
                finish = closing_delimiter_line(source_lines, max_line)
                next unless start && finish && finish >= start

                return source_lines[(start - 1)..(finish - 1)].join
              end
              nil
            end

            def opening_delimiter_line(source_lines, line)
              (line - 1).downto([line - 9, 1].max) do |index|
                return index + 1 if source_lines[index].to_s.strip
                  .match?(/\A\|={3,}\z/)
              end
              line
            end

            def closing_delimiter_line(source_lines, line)
              index = line
              while index < source_lines.length
                return index + 1 if source_lines[index].to_s.strip
                  .match?(/\A\|={3,}\z/)

                index += 1
              end
              line
            end

            # Rebuild the cell grid with spans: the parser's row grouping
            # assumes a cell without a colspan spans one column, so a
            # rowspan/colspan cell leaves the following cells in the wrong
            # rows. Place each cell in source order in the next free grid
            # slot, accounting for the span slots it occupies.
            def regrid_rows(rows, columns, headers, footers)
              cells = rows.flat_map { |row| Array(row.cells) }
              grid = {}
              placed = []
              positions = {}.compare_by_identity
              current_row = 0
              cells.each do |cell|
                colspan = [[cell.colspan.to_i, 1].max, columns].min
                rowspan = [cell.rowspan.to_i, 1].max
                row_index = current_row
                col = nil
                loop do
                  col = free_slot(grid, row_index, colspan, rowspan, columns)
                  break if col

                  row_index += 1
                end
                (row_index...(row_index + rowspan)).each do |r|
                  (col...(col + colspan)).each do |c|
                    grid[[r, c]] = true
                  end
                end
                placed << [row_index, col, cell]
                positions[cell] = col
                current_row = row_index
              end
              row_count = placed.map(&:first).max.to_i + 1
              new_rows = Array.new(row_count) do |r|
                row = ::Ceradoc::CoreModel::TableRow.new
                row.cells = placed.select { |index, _, _| index == r }
                  .sort_by { |_, col, _| col }.map { |_, _, cell| cell }
                row
              end
              new_rows.each_with_index do |row, r|
                row.header = r < headers
                row.set_attr("footer", "true") if footers.positive? &&
                  r >= new_rows.size - footers
              end
              [new_rows, positions]
            end

            def free_slot(grid, row_index, colspan, rowspan, columns)
              (0..(columns - colspan)).each do |col|
                fits = (row_index...(row_index + rowspan)).all? do |r|
                  (col...(col + colspan)).none? { |c| grid[[r, c]] }
                end
                return col if fits
              end
              nil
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

            def apply_column_specs(table, rows, positions = nil)
              columns = ::Metanorma::Document::Builder::TableColumns
                .parse(table.cols)
              return if columns.empty?

              rows.each do |row|
                column = 0
                Array(row.cells).each do |cell|
                  index = positions ? positions[cell] : nil
                  spec = columns[index || column]
                  apply_cell_column_spec(cell, spec, row) if spec
                  base = index || column
                  column = base +
                    (cell.colspan.to_i.positive? ? cell.colspan.to_i : 1)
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
            # The parse model folds a line break between cells into the row,
            # so the source line after the row's first line decides
            # whether the row continues onto another line.
            def single_line_row?(row)
              columns = Array(row.columns)
              return false if columns.empty?

              starts = columns.filter_map(&:source_line).uniq
              return false if starts.size > 1

              columns.all? do |column|
                Array(column.content).map(&:to_s).join.chomp("\n")
                  .count("\n").zero?
              end
            end

            def header_cells_row?(row)
              columns = Array(row&.columns)
              return false if columns.empty?

              columns.all? { |column| column.style.to_s == "h" }
            end

            def implicit_header_row?(source_rows)
              return false if source_rows.size < 2
              return false unless single_line_row?(source_rows.first)

              first = source_row_lines(source_rows[0])
              second = source_row_lines(source_rows[1])
              return false if first.empty? || second.empty?
              return false if second.min - first.max <= 1
              return false if row_continues?(source_rows[0], first.min)
              return false if delimiter_gap?(source_rows[0], first.min)

              true
            end

            # Asciidoctor's implicit header requires the table body to start
            # on the line right after the opening delimiter: a blank line
            # there makes the first row a body row.
            def delimiter_gap?(row, line)
              return false if @source_lines.empty? || line.to_i.zero?

              markers = row_markers(row)
              @source_lines.each do |lines|
                row_line = lines[line - 1]
                next unless row_line
                next unless markers.empty? || markers.any? do |marker|
                  row_line.include?(marker)
                end

                previous = lines[line - 2]
                return previous.nil? || previous.strip.empty?
              end
              false
            end

            # Whether the source line after the row's first line still holds
            # the row (a line break between cells the parse model folds
            # into the row). Only consulted when the paired source text is
            # available and the row can be located in it.
            def row_continues?(row, line)
              return false if @source_lines.empty? || line.to_i.zero?

              markers = row_markers(row)
              return false if markers.empty?

              @source_lines.each do |lines|
                row_line = lines[line - 1]
                next unless row_line && markers.any? do |marker|
                  row_line.include?(marker)
                end

                following = lines[line]
                return !following.nil? && !following.strip.empty?
              end
              false
            end

            def row_markers(row)
              Array(row.columns).filter_map do |column|
                text = parsed_plain_text(Array(column.content)).strip
                next if text.empty?

                text.split(/\s+/).first.to_s
              end
            end

            def parsed_plain_text(node)
              return "" if node.nil?
              if node.is_a?(Array)
                return node.map { |child| parsed_plain_text(child) }.join
              end
              return node if node.is_a?(String)

              if node.respond_to?(:text) && !node.text.to_s.empty?
                return node.text.to_s
              end
              if node.respond_to?(:content)
                return parsed_plain_text(Array(node.content))
              end

              node.to_s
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
