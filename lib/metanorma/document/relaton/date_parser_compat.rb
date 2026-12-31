# frozen_string_literal: true

require "date"
require "relaton/bib"

module Metanorma
  module Document
    module Relaton
      # Relaton::Core::DateParser matches loose date patterns and parses the
      # captured text with Date.strptime; free-text dates that happen to match
      # a pattern raise Date::Error instead of yielding no date ("circa 2000"
      # matches /\w+\s\d{4}/ and is read as "%B %Y"). The document models keep
      # an unparseable date as text, so a failed parse is a nil date rather
      # than an exception.
      module DateParserCompat
        def parse_date(date, str: true)
          super
        rescue Date::Error, ArgumentError
          nil
        end

        private

        def format_date(date, format, str, outformat = nil)
          super
        rescue Date::Error, ArgumentError
          nil
        end
      end
    end
  end
end

# Loading relaton/core registers Relaton::Core::DateParser; prepend the
# tolerant implementation so every includer (StringDate, the flavor parsers)
# sees it.
Relaton::Core::DateParser.prepend(
  Metanorma::Document::Relaton::DateParserCompat,
)
