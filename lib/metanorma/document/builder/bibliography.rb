# frozen_string_literal: true

require "relaton/db/registry"

module Metanorma
  module Document
    class Builder
      # Resolves a bibliography entry to its Relaton bibliographic item: the
      # flavor's reference parser reads the entry's citation, the Relaton
      # database resolves the citation to a Relaton record, and the item is
      # that record — or the item built from the parsed citation (identifiers
      # as Pubid models, publishers taken from the Pubid identifier) when the
      # database has no record for it.
      class Bibliography
        def initialize(converter, node)
          @converter = converter
          @node = node
        end

        def resolve(entry)
          ref = reference(reference_source(entry))
          item = fetch(ref) || from_citation(ref)
          anchor = entry.anchor_name.to_s
          unless anchor.empty?
            item.extend(::Metanorma::Document::ReferenceAnchor)
            item.anchor = anchor
            item.id = "_#{Metanorma::Utils.random_uuid}"
          end
          item
        end

        private

        # The entry as the source wrote it: the bibliography anchor with its
        # display identifier, then the formatted reference in italics.
        def reference_source(entry)
          document_id = entry.document_id.to_s.strip
          return entry.ref_text.to_s if document_id.empty?

          anchor = entry.anchor_name.to_s
          return "<em>#{entry.ref_text}</em>" if anchor.empty?

          %(<ref id="#{anchor}">[#{document_id}]</ref>, <em>#{entry.ref_text}</em>)
        end

        def reference(source)
          ref = @converter.reference1code(source, nil)
          ref[:code] &&= @converter.supply_ref_prefix(ref[:code])
          ref[:ord] = 0
          if (cutoff = @converter.biblio_cutoff(@node))
            ref[:publication_date_before] = cutoff
          end
          ref
        end

        def fetch(ref)
          return nil if @converter.unfetchable_ref_code?(ref)

          db.fetch(ref[:code], ref[:year], ref)
        rescue ::Relaton::RequestError
          @converter.log.add("STANDOC_40", nil, params: [ref[:code]])
          nil
        rescue StandardError
          # An unreadable database answer leaves the reference unretrieved.
          nil
        end

        def db
          @db ||= ::Relaton::Db.init_bib_caches(
            local_cache: local_cache,
            global_cache: global_cache,
            flush_caches: @node.attr("flush-caches"),
          )
        end

        def local_cache
          local = @node.attr("local-cache") || @node.attr("local-cache-only")
          return nil if local.nil?

          docfile = @node.attr("docfile")
          return local unless docfile

          File.expand_path(local.empty? ? "relaton" : local,
                           File.dirname(docfile))
        end

        def global_cache
          return false if @node.attr?("no-isobib-cache")

          !@node.attr?("local-cache-only")
        end

        # The item from the parsed citation, for a citation the database has
        # no record for: a non-ISO citation is the legacy reference renderer's
        # formatted reference record, an ISO citation the reconstructed
        # standard record.
        def from_citation(ref)
          return unfetched_citation(ref) if ref[:process].to_i.zero?

          match = ref[:match]
          ::Relaton::Bib::ItemData.new(
            type: "standard",
            title: [citation_title(reference_text(match_field(match, :text).to_s))],
            docidentifier: citation_identifiers(ref),
            date: citation_dates(ref),
            contributor: citation_publishers(citation_code(ref)),
            language: Array(@converter.lang),
            script: Array(@converter.script),
          )
        end

        # The legacy reference renderer's record for a citation the database
        # has no record for: the formatted reference text, the citation's
        # identifiers and document number, the document's language and script.
        def unfetched_citation(ref)
          match = ref[:match]
          code = ref[:analyse_code] || {}
          year = unfetched_year(code[:id])
          item = ::Relaton::Bib::ItemData.new(
            formattedref: ::Metanorma::Document::FormattedReference.new(
              format: "application/x-isodoc+xml",
              content: formattedref_text(match_field(match, :text)),
            ),
            docidentifier: unfetched_identifiers(match, code),
            docnumber: unfetched_docnumber(code),
            date: [citation_date("published", year)].compact,
            language: Array(@converter.lang),
            script: Array(@converter.script),
          )
          item.schema_version = nil
          item
        end

        def formattedref_text(text)
          decoded = ::Metanorma::Utils.unescape_html(text.to_s.gsub("&amp;amp;", "&amp;"))
          ::Metanorma::Utils::SmartFormat.triggers?(decoded) ?
            ::Metanorma::Utils::SmartFormat.apply(decoded) : decoded
        end

        def unfetched_identifiers(match, code)
          values = [match_field(match, :usrlbl), code[:usrlabel]]
          if (id = code[:id])
            values << (/\A\d+\z/.match?(id) ? "[#{id}]" : id)
          end
          values.filter_map do |value|
            unfetched_identifier(value, code[:type])
          end
        end

        def unfetched_identifier(value, codetype = nil)
          value = value.to_s
          return if value.strip.empty?

          if /\A\[\d+\]\z/.match?(value) || /\A\(.+\)/.match?(value)
            docidentifier(meta_code(value), "metanorma")
          elsif %w(attachment repo path).include?(codetype.to_s) ||
              /\A\d+\z/.match?(value.strip)
            docidentifier(strip_nofetch(value), nil)
          else
            idtype, = route_identifier(value)
            docidentifier(strip_nofetch(value), idtype)
          end
        end

        def strip_nofetch(value)
          value.to_s.sub(/\Anofetch\((.+)\)\z/, "\\1")
        end

        def meta_code(code)
          if code.start_with?("(")
            balance, = extract_balanced_parentheses(code)
            return "[#{balance}]" if balance
          end
          %w(dropid hidden nofetch local-file amend nostatus).reduce(code) do |value, key|
            value.sub(/\A#{key}\((.+)\)\z/, "\\1")
          end
        end

        def extract_balanced_parentheses(code)
          return [nil, code] unless code.start_with?("(")

          count = 0
          code.each_char.with_index do |char, index|
            count += 1 if char == "("
            if char == ")"
              count -= 1
              count.zero? or next
              return [code[1...index], code[(index + 1)..] || ""]
            end
          end
          [nil, code]
        end

        def unfetched_docnumber(code)
          id = code[:id].to_s
          return nil if id.empty?

          return nil if /\A\d+\z/.match?(id) || /\A\(.+\)\z/.match?(id)

          id = id.sub(/[:-](?:19|20)[0-9][0-9]\z/, "")
          number = ::Metanorma::Utils.unescape_html(id).sub(/\A[^\d]*/, "")
          number.empty? ? nil : number
        end

        def unfetched_year(id)
          id = id.to_s
          return nil if /[:-](?:19|20)[0-9][0-9].*?[:-](?:19|20)[0-9][0-9]\z/.match?(id)

          match = /[:-]((?:19|20)[0-9][0-9])\z/.match(id)
          match && match[1]
        end

        # A named capture of the reference parser's match: the parser's
        # regexes declare different named groups.
        def match_field(match, name)
          match.names.include?(name.to_s) ? match[name] : nil
        end

        def citation_title(text)
          ::Relaton::Bib::Title.new(type: "main", format: "text/plain", content: text)
        end

        def reference_text(text)
          ::Metanorma::Utils.unescape_html(text.gsub("&amp;amp;", "&amp;"))
            .sub(%r{\A<em>(.*)</em>\z}m, "\\1")
        end

        def citation_identifiers(ref)
          match = ref[:match]
          code = ref[:analyse_code] || {}
          [match_field(match, :usrlbl), code[:usrlabel], citation_code(ref)]
            .filter_map { |id| document_identifier(id) }
        end

        def citation_code(ref)
          match = ref[:match]
          code = match_field(match, :code).to_s
          year = match_field(match, :year)
          year ? "#{code}:#{year}" : code
        end

        # The identifier as its citation states it: a metanorma label, a bare
        # number, or a standard code the Relaton registry routes to its flavor
        # (the content is the flavor's Pubid identifier).
        def document_identifier(code)
          code = code.to_s
          return if code.strip.empty?

          if /\A\[\d+\]\z/.match?(code) || /\A\(.+\)/.match?(code)
            docidentifier(code, "metanorma")
          elsif /\A\d+\z/.match?(code.strip)
            docidentifier(code, nil)
          else
            idtype, pubid = route_identifier(code)
            docidentifier(pubid || code, idtype)
          end
        end

        # A standard code routed to its Relaton flavor through the registry:
        # the flavor's docidentifier type and its parsed Pubid identifier
        # when the flavor's own parse matched.
        def route_identifier(code)
          registry = ::Relaton::Db::Registry.instance
          stdclass, pubid = registry.route(code)
          [registry[stdclass]&.idtype, pubid]
        rescue ::Relaton::UnknownReferenceError
          [nil, nil]
        end

        def docidentifier(content, type)
          klass = content.is_a?(::Pubid::Iso::Identifier) ? ::Relaton::Iso::Docidentifier : ::Relaton::Bib::Docidentifier
          klass.new(type: type, content: content)
        end

        def citation_dates(ref)
          match = ref[:match]
          case ref[:process]
          when 2
            [citation_date("published", "--")]
          when 3
            if ref[:year].to_s == "--" || match_field(match, :year).to_s == "--"
              [citation_date("published", "--")]
            else
              [citation_date("published", ref[:year] || match_field(match, :year))].compact
            end
          else
            [citation_date("published", ref[:year])].compact
          end
        end

        def citation_date(type, year)
          return if year.nil? || year.to_s.empty?

          range = /\A(?<from>[0-9]+)(?:-+(?<to>[0-9]+))?\z/.match(year.to_s) or
            return
          if range[:to]
            ::Relaton::Bib::Date.new(type: type, from: range[:from], to: range[:to])
          else
            ::Relaton::Bib::Date.new(type: type, at: range[:from])
          end
        end

        # The publisher organizations the citation code names, from the Pubid
        # identifier: the publisher and its copublishers.
        def citation_publishers(code)
          publisher_bodies(::Pubid.parse(code.to_s)).map do |body|
            ::Relaton::Bib::Contributor.new(
              role: [::Relaton::Bib::Contributor::Role.new(type: "publisher")],
              organization: organization(body),
            )
          end
        rescue StandardError
          []
        end

        def publisher_bodies(identifier)
          publisher = identifier.publisher
          return [] if publisher.nil?

          bodies = [publisher.body]
          bodies.concat(Array(identifier.copublishers).map(&:body))
          bodies.compact.uniq
        end

        def organization(abbreviation)
          record = ::Relaton.organization(abbreviation)
          ::Relaton::Bib::Organization.new(
            name: [::Relaton::Bib::TypedLocalizedString.new(content: record.name.to_s)],
            abbreviation: ::Relaton::Bib::LocalizedString.new(content: abbreviation),
          )
        rescue StandardError
          ::Relaton::Bib::Organization.new(
            name: [::Relaton::Bib::TypedLocalizedString.new(content: abbreviation)],
          )
        end
      end
    end
  end
end
