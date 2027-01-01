# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # The legacy AsciiDoc converter's `tr-style:[...]` and
          # `td-style:[...]` inline macros hang CSS styles on the enclosing
          # table row or cell. The CoreModel keeps their markup as literal
          # text; extract the styles and remove the markup.
          class TableStyles
            MARKER = /(tr-style|td-style):\[([^\]]*)\]/.freeze
            SKIP_ATTRIBUTES = %i[
              element_order metadata_entries element_attributes edges
            ].freeze
            private_constant :MARKER, :SKIP_ATTRIBUTES

            def self.apply(core)
              new.apply(core)
              core
            end

            def apply(core)
              collect_tables(core).each { |table| process_table(table) }
            end

            private

            def collect_tables(node, seen = {}.compare_by_identity, out = [])
              return out if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| collect_tables(child, seen, out) }
                return out
              end
              return out unless node.is_a?(::Lutaml::Model::Serializable)

              out << node if node.is_a?(::Ceradoc::CoreModel::Table)
              WalkableAttributes.names(node.class).each do |name|
                value = node.public_send(name)
                next unless value.is_a?(Array) ||
                  value.is_a?(::Lutaml::Model::Serializable)

                collect_tables(value, seen, out)
              end
              out
            end

            def process_table(table)
              Array(table.rows).each do |row|
                row_styles = []
                Array(row.cells).each do |cell|
                  cell_styles = extract_cell_styles(cell, row_styles)
                  next if cell_styles.empty?

                  cell.set_attr("td-style", cell_styles.join(";"))
                end
                next if row_styles.empty?

                row.set_attr("tr-style", row_styles.join(";"))
              end
            end

            def extract_cell_styles(cell, row_styles)
              cell_styles = []
              each_text_content(cell) do |node|
                text = node.text.to_s
                next unless text.include?("tr-style:") ||
                  text.include?("td-style:")

                node.text = text.gsub(MARKER) do
                  kind = Regexp.last_match(1)
                  value = Regexp.last_match(2)
                  if kind == "tr-style"
                    row_styles << value
                  else
                    cell_styles << value
                  end
                  ""
                end
              end
              cell_styles
            end

            def each_text_content(node, seen = {}.compare_by_identity, &blk)
              return if node.nil? || seen[node]
              return if node.is_a?(::Ceradoc::CoreModel::Table)

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| each_text_content(child, seen, &blk) }
                return
              end
              return unless node.is_a?(::Lutaml::Model::Serializable)

              yield node if node.is_a?(::Ceradoc::CoreModel::TextContent)
              WalkableAttributes.names(node.class).each do |name|
                next if SKIP_ATTRIBUTES.include?(name)

                value = node.public_send(name)
                each_text_content(value, seen, &blk) if
                  value.is_a?(Array) ||
                    value.is_a?(::Lutaml::Model::Serializable)
              end
            end
          end
        end
      end
    end
  end
end
