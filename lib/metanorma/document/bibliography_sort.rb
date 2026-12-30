# frozen_string_literal: true

require "yaml"
require "moxml"

module Metanorma
  module Document
    # Declarative bibliography sort criteria, per flavor and per document.
    #
    # The sort runs on the bibliography model items (Relaton ItemData) and
    # never on serialized XML. The flavor's declaration (data/bibliography_sort.yml)
    # names the ordered sort keys and the criteria each one reads; a
    # document overrides the publisher rank table with
    # `:sort-biblio-<abbrev>: <rank>: <name>` attributes and disables the
    # sort with `:sort-biblio: false`.
    class BibliographySort
      DATA_PATH = File.expand_path("../../../data/bibliography_sort.yml",
                                   __dir__)

      class << self
        def default
          @default ||= new
        end

        def reset!
          @default = nil
        end
      end

      def initialize(flavor: nil, node: nil, data_path: DATA_PATH)
        data = YAML.safe_load_file(data_path, aliases: true) || {}
        flavors = data["flavors"] || {}
        @config = flavors[flavor.to_s] || flavors["default"] || {}
        @node = node
        apply_document_overrides
      end

      def enabled?
        return false if @node&.attr("sort-biblio") == "false"

        order == "sorted"
      end

      # `sorted` (the declared keys) or `citation` (the order the references
      # are cited in); a document may override with :sort-biblio-order:.
      def order
        @node&.attr("sort-biblio-order") || @config["order"] || "sorted"
      end

      # The items in the declared sort order; the items themselves (the
      # model objects), never a serialized form.
      def sort(items)
        return items unless enabled?

        items.sort_by { |item| key(item) }
      end

      private

      def apply_document_overrides
        table = document_publisher_table or return

        rank = @config["publisher_rank"] || {}
        @config = @config.merge(
          "publisher_rank" => rank.merge("table" => table),
        )
      end

      # :sort-biblio-<abbrev>: <rank>: <name> document attributes replace
      # the flavor's default publisher rank table.
      def document_publisher_table
        return nil unless @node

        rows = []
        @node.attributes.each do |name, value|
          match = /\Asort-biblio-(?<abbrev>.+)\z/.match(name.to_s) or next
          rank_s, title = value.to_s.split(":", 2)
          rank = Integer(rank_s.to_s.strip, exception: false) or next
          rows << { "abbrev" => match[:abbrev].strip,
                    "name" => title&.strip, "rank" => rank }
        end
        rows.empty? ? nil : rows
      end

      def key(item)
        Array(@config["keys"]).map { |field| field_value(field, item) }
      end

      def field_value(field, item)
        case field
        when "publisher_rank" then publisher_rank(item)
        when "second_publisher" then second_publisher(item)
        when "docid_type" then reference_identifier(item)&.type.to_s
        when "docnumber" then docnumber_key(item)
        when "metanorma_id" then identifier_of_type(item, "metanorma").to_s
        when "part" then part_key(item)
        when "docid" then reference_identifier(item)&.content.to_s
        when "title" then reference_title(item).to_s
        else ""
        end
      end

      # ---- publisher rank ------------------------------------------------

      def publisher_rank(item)
        rank = @config["publisher_rank"] || {}
        entry = publisher_sort_match(item, rank["table"] || [])
        return entry["rank"] if entry

        klass = standards_class(item, rank["standards_classes"] || [])
        return klass["rank"] if klass

        if standards_reference?(item)
          rank["standards_rank"] || 3
        else
          rank["literature_rank"] || 4
        end
      end

      # A classed standards class (regional, national, ...) matched on the
      # publisher abbreviation or the docidentifier type.
      def standards_class(item, classes)
        abbrevs = publisher_organizations(item).filter_map do |org|
          org.abbreviation&.content&.to_s&.strip
        end
        types = Array(item.docidentifier).map { |d| d.type.to_s }
        Array(classes).sort_by { |c| c["rank"] }.find do |klass|
          pubs = Array(klass["publishers"]).map(&:to_s)
          dids = Array(klass["docid_types"]).map(&:to_s)
          abbrevs.any? { |a| pubs.any? { |p| a.casecmp?(p) } } ||
            types.any? { |t| dids.include?(t) }
        end
      end

      def publisher_sort_match(item, table)
        orgs = publisher_organizations(item)
        Array(table).sort_by { |entry| entry["rank"] }.find do |entry|
          orgs.any? { |org| publisher_org_match?(org, entry) }
        end
      end

      def second_publisher(item)
        rank = @config["publisher_rank"] || {}
        table = rank["table"] || []
        entry = publisher_sort_match(item, table) or return ""
        publisher_organizations(item)
          .reject { |org| publisher_org_match?(org, entry) }
          .filter_map do |org|
            (org.abbreviation&.content ||
              Array(org.name).first&.content)&.to_s&.strip
          end
          .reject(&:empty?).min || ""
      end

      def publisher_organizations(item)
        Array(item.contributor).select do |contributor|
          Array(contributor.role).any? { |role| role.type.to_s == "publisher" }
        end.filter_map(&:organization)
      end

      def publisher_org_match?(org, entry)
        abbr = org.abbreviation&.content&.to_s&.strip
        name = Array(org.name).first&.content&.to_s&.strip
        names = Array(entry["name"]).map { |n| n.to_s.strip }.reject(&:empty?)
        (!entry["abbrev"].to_s.empty? && abbr&.casecmp?(entry["abbrev"])) ||
          (!name.to_s.empty? && names.include?(name))
      end

      # ---- standards reference -------------------------------------------

      def standards_reference?(item)
        rules = @config["standards_reference"] || {}
        skip_types = Array(rules["skip_types"])
        skip_prefixes = Array(rules["skip_prefixes"])
        untyped = rules.fetch("untyped_counts", false)
        Array(item.docidentifier).any? do |docid|
          type = docid.type.to_s
          if type.empty?
            untyped
          else
            !skip_types.include?(type) &&
              skip_prefixes.none? { |prefix| type.start_with?(prefix) }
          end
        end
      end

      def reference_identifier(item)
        docids = Array(item.docidentifier)
        docids.find(&:primary) ||
          docids.find { |docid| countable_docid?(docid) }
      end

      def countable_docid?(docid)
        rules = @config["standards_reference"] || {}
        type = docid.type.to_s
        return false if type.empty?

        !Array(rules["skip_types"]).include?(type) &&
          Array(rules["skip_prefixes"]).none? { |p| type.start_with?(p) }
      end

      def identifier_of_type(item, type)
        docid = Array(item.docidentifier).find { |d| d.type.to_s == type }
        docid&.content
      end

      # ---- numbers, title --------------------------------------------------

      def docnumber_key(item)
        rules = @config["docnumber"] || {}
        num = item.docnumber.to_s
        return format("%0#{rules["width"] || 9}d", num.to_i) unless num.empty?

        if rules["fallback"] == "metanorma_id"
          metaid = identifier_of_type(item, "metanorma").to_s
          metaid.match?(/\A\[\d+\]\z/) ? "" : metaid
        end
      end

      def part_key(item)
        rules = @config["part"] || {}
        content = reference_identifier(item)&.content.to_s
        pattern = Regexp.new(rules["pattern"] || '\d-(\d+)')
        part = content[pattern, 1]
        format("%0#{rules["width"] || 9}d", part.to_i)
      end

      def reference_title(item)
        rules = @config["title"] || {}
        types = Array(rules["types"])
        titles = Array(item.title)
        main = titles.find { |t| types.include?(t.type.to_s) } || titles.first
        main&.content&.to_s || formattedref_title(item)
      end

      # The formatted reference's text content, not its markup: the legacy
      # sort reads the formattedref element's text (formatted references
      # carry smallcap/em/link markup).
      def formattedref_title(item)
        content = item.formattedref&.content
        return nil if content.nil?

        text = content.to_s
        return text unless text.include?("<")

        Moxml::DocumentFragment.parse(text).text
      rescue StandardError
        text
      end
    end
  end
end
