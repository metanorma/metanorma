# frozen_string_literal: true

require "moxml"

module Metanorma
  module Docx
    # The bibdata values a header or footer can name: identifier, year,
    # holder (copyright), publisher, agency, title and edition. A value
    # the document lacks is empty.
    #
    # It reads the XML, not the model, for the reason CoverRenderer does.
    class PageFields
      # @param source [Moxml::Element, Moxml::Document, String, nil] the
      #   document or its <bibdata> (Bibdata).
      def initialize(source)
        @bib = Bibdata.extract(source) || empty_bibdata
      end

      def to_h
        { identifier: identifier, year: year, holder: holder,
          publisher: publisher, agency: agency, title: title,
          edition: edition }
      end

      private

      def empty_bibdata
        Moxml.new.create_document.create_element("bibdata")
      end

      # The primary identifier, else the first one with a number.
      def identifier
        ids = @bib.xpath("docidentifier").reject do |id|
          id["type"].to_s.match?(CoverRenderer::MACHINE_IDENTIFIERS)
        end
        ids.partition { |id| id["primary"] == "true" }.flatten(1)
          .map { |id| text(id) }
          .grep_v(CoverRenderer::UNNUMBERED_IDENTIFIER).first
      end

      def year
        text(@bib.at_xpath("copyright/from")) ||
          text(@bib.at_xpath("date[@type = 'published']/on"))&.slice(0, 4)
      end

      def holder
        names(@bib.xpath("copyright/owner/organization"), "name").join(", ")
      end

      def publisher
        names(publishers, "name").join(", ")
      end

      # The publishers by their short names.
      def agency
        publishers.filter_map do |org|
          text(org.at_xpath("abbreviation")) || text(org.at_xpath("name"))
        end.join("/")
      end

      def publishers
        @bib.xpath("contributor[role/@type = 'publisher']/organization")
      end

      def title
        text(@bib.at_xpath("title[@type = 'main']") || @bib.at_xpath("title"))
      end

      # The bare edition, not the worded copy presentation XML adds.
      def edition
        text(@bib.at_xpath("edition[not(@language) or @language = '']") ||
             @bib.at_xpath("edition"))
      end

      def names(organizations, element)
        organizations.filter_map { |org| text(org.at_xpath(element)) }.uniq
      end

      def text(node)
        value = node ? node.text.gsub(/\s+/, " ").strip : ""
        value unless value.empty?
      end
    end
  end
end
