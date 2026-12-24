# frozen_string_literal: true

require "nokogiri"

module Metanorma
  module Docx
    # Renders the cover lines below the document title, from the bibdata:
    # identifiers, edition and version, stage and doctype, dates,
    # contributors, security, recipient and URI.
    #
    # It reads the XML, not the model: the standoc root parses bibdata as a
    # generic bibliographic item, which drops <ext>. Where the
    # presentation XML carries a localised copy of an element
    # (@language), that copy is drawn.
    class CoverRenderer
      # Identifier types that are machine keys, not cover text.
      MACHINE_IDENTIFIERS = /\A(urn|iso-tc|iso-reference|rfc-anchor)/i

      # URI types that link to renderings or records of the document.
      FILE_URIS = %w[xml presentation pdf doc docx html rxl relaton alt
                     rss].freeze

      DATE_PARTS = %w[on from to].freeze

      # An identifier whose document number is missing (":2020").
      UNNUMBERED_IDENTIFIER = /(\A|\s):/

      # A stage or doctype with no display copy: a lower-case slug.
      SLUG = /\A[a-z0-9]+(-[a-z0-9]+)*\z/

      def initialize(resolver:)
        @resolver = resolver
      end

      # Append the cover lines of +xml+ to +doc+; returns the lines drawn.
      def render(xml, doc)
        lines(xml).each { |line| doc << paragraph(line) }
      end

      private

      def lines(xml)
        document = Nokogiri::XML(xml.to_s, &:huge)
        document.remove_namespaces!
        bib = document.at_xpath("/*/bibdata")
        return [] unless bib

        @language = document_language(bib)
        bibdata_lines(bib).flatten.compact.uniq
      end

      def bibdata_lines(bib)
        [identifiers(bib), edition(bib), version(bib), status(bib),
         dates(bib), contributors(bib), restrictions(bib), uris(bib)]
      end

      def document_language(bib)
        text(bib.at_xpath("language[@current = 'true']")) ||
          text(bib.at_xpath("language"))
      end

      def paragraph(line)
        para = Uniword::Builder::ParagraphBuilder.new
        style = @resolver.paragraph_style(:cover_line)
        para.style = style if style
        para << line
        para
      end

      def identifiers(bib)
        all = bib.xpath("docidentifier").reject do |id|
          id["type"].to_s.match?(MACHINE_IDENTIFIERS)
        end
        localised(all).map { |id| text(id) }
          .grep_v(UNNUMBERED_IDENTIFIER)
      end

      # A bare number takes the "Edition" label; presentation XML adds a
      # worded copy ("second edition", "Version 7") for most flavors.
      def edition(bib)
        value = text(localised(bib.xpath("edition")).first)
        value&.match?(/\A\d+\z/) ? "Edition #{value}" : value
      end

      # <version> holds its parts as children, or is plain text.
      def version(bib)
        bib.xpath("version").flat_map do |node|
          next plain_version(bib, node) if node.element_children.empty?

          [labelled("Revision date", text(node.at_xpath("revision-date"))),
           labelled("Draft", text(node.at_xpath("draft")), " "),
           text(node.at_xpath("content"))]
        end
      end

      # A plain-text version that is a timestamp of one of the dates adds
      # nothing to the date lines.
      def plain_version(bib, node)
        value = without_time(text(node))
        dates = bib.xpath("date/*").map { |date| without_time(text(date)) }
        value unless dates.include?(value)
      end

      # A published document shows no stage.
      def status(bib)
        stage = display_value(bib.xpath("status/stage"))
        stage = nil if stage&.casecmp?("published")
        [stage, display_value(bib.xpath("ext/doctype"))]
      end

      # The localised copy, else the slug in words. A numeric code has no
      # display form.
      def display_value(nodes)
        value = text(localised(nodes).first)
        return if value&.match?(/\A[\d.]+\z/)
        return value unless value&.match?(SLUG)

        value.split("-").map(&:capitalize).join(" ")
      end

      def dates(bib)
        bib.xpath("date").map do |date|
          value = DATE_PARTS.filter_map do |name|
            without_time(text(date.at_xpath(name)))
          end.join("–")
          value = text(date) if value.empty?
          labelled(capitalize(date["type"]), value)
        end
      end

      # Committees and groups first, then people and organizations by role.
      def contributors(bib)
        nodes = bib.xpath("contributor")
        groups = nodes.flat_map { |c| subdivisions(c) }
        others = nodes.filter_map do |c|
          next unless c.xpath("organization/subdivision").empty?

          contributor(c)
        end
        groups + others
      end

      def subdivisions(contributor)
        contributor.xpath("organization/subdivision").map do |sub|
          name = [sub.xpath("name"), sub.xpath("identifier")]
            .filter_map { |nodes| text(localised(nodes).first) }.join(" ")
          labelled(sub["type"] || "Committee", name)
        end
      end

      def contributor(node)
        name = node.at_xpath("person") ? person(node) : organization(node)
        role = node.at_xpath("role")
        return name unless node.at_xpath("person") && role

        label = text(localised(role.xpath("description")).first) ||
          capitalize(role["type"])
        labelled(label, name)
      end

      def person(node)
        name = node.at_xpath("person/name")
        return unless name

        full = person_name(name)
        orgs = affiliations(node)
        orgs.empty? ? full : "#{full} (#{orgs.join(', ')})"
      end

      def person_name(name)
        text(localised(name.xpath("completename")).first) ||
          name.xpath("prefix | forename | initial | surname | addition")
            .filter_map { |part| text(part) }.join(" ")
      end

      def affiliations(node)
        node.xpath("person/affiliation/organization/name")
          .filter_map { |org| text(org) }.uniq
      end

      def organization(node)
        text(localised(node.xpath("organization/name")).first)
      end

      def restrictions(bib)
        %w[security recipient].flat_map do |name|
          bib.xpath("ext/#{name}").map { |node| text(node) }
        end
      end

      def uris(bib)
        bib.xpath("uri").reject { |uri| FILE_URIS.include?(uri["type"]) }
          .map { |uri| text(uri) }
      end

      # The nodes in the document language, else those with no language,
      # else all of them.
      def localised(nodes)
        [@language, nil, ""].uniq.each do |language|
          next if language.nil? && @language.nil?

          found = nodes.select { |node| node["language"] == language }
          return found unless found.empty?
        end
        nodes.to_a
      end

      def labelled(label, value, separator = ": ")
        return if value.nil? || value.empty?
        return value if label.nil? || label.empty?

        "#{label}#{separator}#{value}"
      end

      def without_time(value)
        value&.sub(/T[\d:.]+(Z|[+-][\d:]+)?\z/, "")
      end

      def capitalize(word)
        word.to_s.tr("-", " ").sub(/\A./, &:upcase)
      end

      def text(node)
        value = node ? node.text.gsub(/\s+/, " ").strip : ""
        value unless value.empty?
      end
    end
  end
end
