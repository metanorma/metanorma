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
              return if source.size != target.size

              source.zip(target).each { |original, table| restore(original, table) }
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
                node.class.attributes.each_key do |name|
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

              headers = header_row_count(original)
              if headers.zero? &&
                  (header_row?(original) || implicit_header_row?(source_rows))
                headers = 1
              end
              footers = footer_row_count(original)
              source_rows.zip(target_rows).each_with_index do |(row, core), i|
                core.header = i < headers
                core.set_attr("footer", "true") if i >= source_rows.size - footers
                restore_cells(row, core)
              end
              apply_column_alignments(table, target_rows)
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

            # AsciiDoc column alignment shorthand from the table's `cols`.
            COLUMN_ALIGNMENTS = {
              "<" => "left", "^" => "center", ">" => "right",
            }.freeze

            def apply_column_alignments(table, rows)
              cols = Array(table.cols).map do |col|
                COLUMN_ALIGNMENTS[col.to_s.strip] || col.to_s.strip
              end
              return if cols.empty?

              rows.each do |row|
                Array(row.cells).each_with_index do |cell, index|
                  alignment = cols[index]
                  next if alignment.to_s.empty?

                  cell.alignment = alignment if cell.alignment.to_s.empty?
                end
              end
            end

            # AsciiDoc's implicit header row: the first row followed by a
            # blank line (`header=true` on the parse model row is the
            # parser's all-header-cells guess, not this rule). The blank
            # line shows as a source-line gap before the second row.
            def implicit_header_row?(source_rows)
              return false if source_rows.size < 2

              first = source_row_lines(source_rows[0])
              second = source_row_lines(source_rows[1])
              return false if first.empty? || second.empty?

              second.min - first.max > 1
            end

            def source_row_lines(row)
              Array(row.columns).filter_map(&:source_line)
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
