# frozen_string_literal: true

module Metanorma
  module Standoc
    class Validate
      # Leptris gives byte columns. Its incomplete-element reports combine
      # the opening line with the closing column. Jing uses the position
      # just after the closing tag and counts UTF-16 code units.
      class SchemaPositions
        def initialize(xml, doc)
          @xml = xml
          @doc = doc
        end

        def normalize(errors)
          incomplete = errors.select { |e| e[:kind] == "incomplete" }
          closing_lines(incomplete) unless incomplete.empty?
          character_columns(errors) unless @xml.ascii_only?
          errors
        end

        # Jing reports disallowed text just after the "</" of the end tag.
        def end_tag(node)
          offset = @xml.byterindex("</", element_limit(node) - 1)
          source = @xml.byteslice(node.byte_offset...offset)
          previous = @xml.byterindex("\n", offset) || -1
          line = node.line + source.count("\n")
          { line: line, column: offset - previous + 2 }
        end

        def self.character_column(line, column)
          return column unless column.to_i.positive?

          prefix = line.byteslice(0, column - 1)
          return column if prefix.ascii_only? || !prefix.valid_encoding?

          (prefix.encode("UTF-16LE").bytesize / 2) + 1
        end

        private

        def closing_lines(errors)
          pending = errors.group_by { |e| e[:line] }
          @doc.xpath("//*").each do |node|
            candidates = pending[node.line] or next
            error = matching_error(candidates, node) or next

            candidates.delete(error)
            error[:line] = closing_line(node)
          end
        end

        def matching_error(candidates, node)
          candidates.find do |e|
            e[:offender] == node.name &&
              e[:column] == node.source_position[:col_end]
          end
        end

        # The next sibling starts exactly after the closing tag. For a
        # last child the parent's closing tag bounds the search instead.
        def closing_line(node)
          limit = element_limit(node)
          return node.line unless limit

          source = @xml.byteslice(node.byte_offset...limit)
          source.rstrip.count("\n") + node.line
        end

        def element_limit(node)
          sibling = node.next_sibling
          return sibling.byte_offset if sibling
          return @xml.bytesize unless node.parent

          limit = element_limit(node.parent)
          @xml.byterindex("</", limit - 1) if limit
        end

        def character_columns(errors)
          by_line = errors.group_by { |e| e[:line] }
          @xml.each_line.with_index(1) do |line, number|
            next if line.ascii_only?

            by_line[number]&.each do |e|
              e[:column] = self.class.character_column(line, e[:column])
            end
          end
        end
      end
    end
  end
end
