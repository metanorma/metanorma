# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      # The AsciiDoc `cols` attribute column specifications (`3a`,
      # `^1a`, `2*`, ...): widths converted to the percentages the legacy
      # Asciidoctor parser gives each column, and the column alignment,
      # vertical alignment and cell style inherited by its cells.
      class TableColumns
        Column = Struct.new(:width, :percentage, :halign, :valign, :style)

        HORIZONTAL = {
          "<" => "left", ">" => "right", "^" => "center",
        }.freeze
        VERTICAL = {
          "<" => "top", ">" => "bottom", "^" => "middle",
        }.freeze
        STYLES = {
          "a" => "asciidoc", "h" => "h",
        }.freeze
        SPEC = /^(?:(\d+)\*)?([<^>](?:\.[<^>]?)?|(?:[<^>]?\.)?[<^>])?(\d+%?|~)?([a-z])?$/
        PRECISION = 4

        def self.parse(specs)
          columns = Array(specs).flat_map { |spec| parse_record(spec.to_s) }
          return [] if columns.empty?

          percentages = widths(columns)
          columns.each_with_index do |column, index|
            column.percentage = percentages[index]
          end
          columns
        end

        def self.parse_record(record)
          record = record.strip
          return [Column.new(1)] if record.empty?

          match = SPEC.match(record)
          return [Column.new(1)] unless match

          halign, valign = alignment(match[2])
          width = if match[3].nil?
                    1
                  elsif match[3] == "~"
                    -1
                  else
                    match[3].to_i
                  end
          style = STYLES[match[4]]
          repeat = match[1] ? match[1].to_i : 1
          Array.new(repeat) { Column.new(width, nil, halign, valign, style) }
        end

        def self.alignment(spec)
          return [nil, nil] if spec.nil? || spec.empty?

          horizontal, vertical = spec.split(".", 2)
          [HORIZONTAL[horizontal], VERTICAL[vertical]]
        end

        def self.widths(columns)
          autowidth = []
          width_base = 0
          columns.each do |column|
            if column.width.negative?
              autowidth << column
            else
              width_base += column.width
            end
          end

          if width_base.positive? || !autowidth.empty?
            unless autowidth.empty?
              if width_base > 100
                width_base = 100
                autowidth.each { |column| column.width = 0 }
              else
                width = ((100.0 - width_base) / autowidth.size)
                  .truncate(PRECISION)
                width = width.to_i if width.to_i == width
                autowidth.each { |column| column.width = width }
                width_base = 100
              end
            end
            percentages = columns.map do |column|
              truncate(column.width.to_f * 100.0 / width_base)
            end
          else
            equal = truncate(100.0 / columns.size)
            percentages = Array.new(columns.size, equal)
          end

          total = percentages.sum
          if total != 100
            percentages[-1] = (100 - total + percentages[-1]).round(PRECISION)
          end
          percentages
        end

        def self.truncate(value)
          value = value.truncate(PRECISION)
          value.to_i == value ? value.to_i : value
        end

        def self.width_string(percentage)
          "#{percentage}%"
        end
      end
    end
  end
end
