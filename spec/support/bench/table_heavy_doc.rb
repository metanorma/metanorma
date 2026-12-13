# frozen_string_literal: true

module Metanorma
  module Bench
    # A deterministic, stem-free document with one large clause. Rows are
    # total data rows, spread as evenly as possible across the subsections.
    class TableHeavyDoc
      def initialize(subsections: 450, rows: 362)
        unless subsections.is_a?(Integer) && subsections.positive? &&
            rows.is_a?(Integer) && rows >= 0
          raise ArgumentError,
                "subsections must be positive and rows non-negative integers"
        end

        @subsections = subsections
        @rows = rows
      end

      def write(path)
        File.write(path, to_adoc)
      end

      def to_adoc
        content = +<<~ADOC
          = Synthetic table benchmark
          :docnumber: 99999
          :doctype: international-standard
          :edition: 1
          :language: en
          :nodoc:
          :no-isobib:

          == Requirements

          Synthetic requirements for repeatable compile measurements.

        ADOC
        @subsections.times do |index|
          content << subsection(index)
        end
        content
      end

      private

      def subsection(index)
        content = "=== Requirement #{index + 1}\n\n" \
                  "The implementation shall support the following values.\n\n"
        count = (@rows / @subsections) + (index < @rows % @subsections ? 1 : 0)
        return content if count.zero?

        content << ".Values for requirement #{index + 1}\n" \
                   "[cols=\"1,3\",options=\"noheader\"]\n|===\n"
        count.times do |row|
          content << "|Value #{index + 1}.#{row + 1} " \
                     "|Synthetic description #{row + 1}.\n"
        end
        content << "|===\n\n"
      end
    end
  end
end
