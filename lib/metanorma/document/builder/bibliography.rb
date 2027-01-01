# frozen_string_literal: true

require "fileutils"
require "pathname"
require "moxml"
require "pubid"
require "relaton/db/registry"
require_relative "../../image"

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
        def initialize(converter, node, attachments: nil, stem_renderer: nil)
          @converter = converter
          @node = node
          @attachments = attachments
          @stem_renderer = stem_renderer
          @prefetched = {}.compare_by_identity
        end

        # A bibliography entry's citation as the reference parser reads it:
        # the display identifier split into its parts and the reference text,
        # into the citation fields the Relaton record (or the unfetched
        # citation record) is built from.
        class Citation
          ISO_DISPLAY = /\A(?<display>(?<usrlbl>\(.+\))?(?<code>(?:ISO|IEC)[^0-9]*\s[0-9-]+|IEV)(?::(?<year>[0-9][0-9-]+))?)\z/m
          ISO_NO_YEAR_DISPLAY = /\A(?<display>(?<usrlbl>\(.+\))?(?<code>(?:ISO|IEC)[^0-9]*\s[0-9-]+|IEV):(?<year>--|–|—|&#821[12];))\z/m
          ISO_ALL_PARTS_DISPLAY = /\A(?<display>(?<usrlbl>\(.+\))?(?<code>(?:ISO|IEC)[^0-9]*\s[0-9]+)(?::(?<year>--|–|—|&#821[12];|[0-9][0-9-]+))?\s\(all\s+parts\))\z/m
          NON_ISO_DISPLAY = /\A(?<display>(?<usrlbl>\(.+\))?(?<code>.+))\z/m

          def initialize(entry, converter)
            @entry = entry
            @converter = converter
          end

          def to_h
            display = @entry.document_id.to_s.strip
            text = @entry.ref_text.to_s
            return {} if display.empty?

            if (match = ISO_DISPLAY.match(display))
              iso(match, text, 1)
            elsif (match = ISO_NO_YEAR_DISPLAY.match(display))
              iso(match, text, 2)
            elsif (match = ISO_ALL_PARTS_DISPLAY.match(display))
              iso(match, text, 3)
            elsif (match = NON_ISO_DISPLAY.match(display))
              non_iso(match, text)
            else
              {}
            end
          end

          private

          def iso(match, text, process)
            analyse = @converter.analyse_ref_code(match[:code])
            ref = {
              process: process,
              code: match[:code],
              match_code: match[:code],
              match_year: match[:year],
              match_usrlbl: match[:usrlbl],
              year: process == 2 ? nil : normal_year(match[:year]),
              usrlbl: match[:usrlbl] || analyse[:usrlabel],
              text: text,
              analyse_code: analyse,
              lang: @converter.lang || :all,
            }
            if process == 2
              ref[:no_year] = true
            elsif process == 3
              yr = normal_year(match[:year])
              ref[:all_parts] = true
              ref[:yr] = yr
              ref[:hasyr] = !yr.nil? && yr != "--"
              ref[:year] = ref[:hasyr] ? yr : nil
              ref[:no_year] = yr == "--"
            end
            ref
          end

          def non_iso(match, text)
            analyse = @converter.analyse_ref_code(match[:code])
            if (analyse[:id] && analyse[:numeric]) || analyse[:nofetch]
              return {
                code: nil, match_code: match[:code], match_year: nil,
                match_usrlbl: match[:usrlbl],
                usrlbl: match[:usrlbl] || analyse[:usrlabel],
                text: text, analyse_code: analyse, hidden: analyse[:hidden],
                lang: @converter.lang || :all,
              }
            end
            id = analyse[:id]
            year = refitem_year(id)
            {
              code: id, match_code: match[:code], match_year: year,
              match_usrlbl: match[:usrlbl],
              localfile: analyse[:localfile], year: year,
              usrlbl: match[:usrlbl] || analyse[:usrlabel],
              text: text, analyse_code: analyse, hidden: analyse[:hidden],
              lang: @converter.lang || :all,
            }
          end

          def refitem_year(code)
            code.to_s.empty? and return nil
            /[:-](?:19|20)[0-9][0-9].*?[:-](?:19|20)[0-9][0-9]\z/.match?(code) and return nil

            match = /[:-]((?:19|20)[0-9][0-9])\z/.match(code)
            match && match[1]
          end

          def normal_year(year)
            /\A&\#821[12];\z/.match?(year.to_s) and return "--"
            /\A\d\d\d\d-\d\d\d\d\z/.match?(year.to_s) and return year
            year&.sub(/\A([0-9]+)-.*\z/, "\\1")
          end
        end

        # XML 1.0 forbids the C0 control characters other than tab, line
        # feed and carriage return. A Relaton record can carry them in its
        # text (the ITU cache embeds a record separator in an abstract);
        # the legacy XML builder stripped them on serialization. Strip them
        # when the record enters the model so the semantic XML stays well
        # formed.
        XML_FORBIDDEN_CONTROLS = /[\u0000-\u0008\u000B\u000C\u000E-\u001F]/.freeze

        # A fetched Relaton record with the characters XML 1.0 forbids
        # removed from its text. A record that carries none is returned
        # unchanged.
        def self.sanitize_record(item)
          return item if item.nil?

          xml = item.to_xml
          return item unless XML_FORBIDDEN_CONTROLS.match?(xml)

          namespace = item.class.namespace
          klass = if namespace.const_defined?(:Item)
                    namespace::Item
                  else
                    ::Relaton::Bib::Item
                  end
          klass.from_xml(xml.gsub(XML_FORBIDDEN_CONTROLS, ""))
        rescue StandardError
          item
        end

        # A structured AsciiBib `[%bibitem]` section: its definition list
        # carries the reference fields directly, without citation parsing.
        def resolve_structured_section(section)
          entries = structured_section_entries(section)
          attributes = structured_section_attributes(section, entries)
          item = ::Relaton::Bib::ItemData.new(**attributes)
          item.schema_version = "v1.5.6"
          item.extend(::Metanorma::Document::ReferenceAnchor)
          anchor = entries.find { |key, _| key == "id" }&.last.to_s
            .strip.gsub(/[^A-Za-z0-9_]/, "")
          unless anchor.empty?
            item.anchor = anchor
            item.id = "_#{Metanorma::Utils.random_uuid}"
          end
          apply_entry_i18n(item)
          item
        end

        def structured_section_entries(section)
          list = Array(section.children).find do |child|
            child.is_a?(::Ceradoc::CoreModel::DefinitionList)
          end
          entries = []
          structured_list_entries(list, nil, entries)
          entries
        end

        def structured_list_entries(list, prefix, out)
          Array(list&.items).each do |item|
            terms = Array(item.terms).map(&:to_s)
            terms = [item.term.to_s] if terms.empty?
            definitions = Array(item.definitions).map(&:to_s)
            last = terms.length - 1
            terms.each_with_index do |term, index|
              key = prefix ? "#{prefix}.#{term}" : term
              if index == last && !definitions.empty?
                definitions.each { |value| out << [key, value] }
              else
                out << [key, nil]
              end
            end
            next unless item.nested

            nested_prefix = [prefix, terms.last.to_s].compact.join(".")
            structured_list_entries(item.nested, nested_prefix, out)
          end
        end

        def structured_section_attributes(section, entries)
          language = @node&.attr("language") || @converter.lang || "en"
          title = section.title.to_s.strip
          docid_type = nil
          docid_content = nil
          docid_fallback = nil
          links = []
          current_link = nil
          dates = []
          current_date = nil
          contributor_groups = []
          current_contributor = nil
          entries.each do |key, value|
            case key
            when "docid"
              docid_fallback = value unless value.to_s.empty?
            when "docid.type"
              docid_type = value unless value.to_s.empty?
            when "docid.id"
              docid_content = value unless value.to_s.empty?
            when "link"
              current_link = {}
              links << current_link
            when "link.type"
              current_link ||= (links << {}).last
              current_link[:type] = value
            when "link.content"
              current_link ||= (links << {}).last
              current_link[:content] = value
            when "date"
              current_date = {}
              dates << current_date
            when "date.type"
              current_date ||= (dates << {}).last
              current_date[:type] = value
            when "date.value"
              current_date ||= (dates << {}).last
              current_date[:value] = value
            when "contributor"
              current_contributor = { value: value }
              contributor_groups << current_contributor
            else
              next unless key.start_with?("contributor.")

              current_contributor ||= {}
              if contributor_groups.last != current_contributor
                contributor_groups << current_contributor
              end
              structured_contributor_field(current_contributor,
                                           key.delete_prefix("contributor."),
                                           value)
            end
          end
          attributes = {}
          unless title.empty?
            attributes[:title] = [::Relaton::Bib::Title.new(
              type: "main", language: language, content: title,
            )]
          end
          uris = links.filter_map do |link|
            content = link[:content].to_s
            next if content.empty?

            ::Relaton::Bib::Uri.new(type: link[:type] || "src",
                                    content: content)
          end
          attributes[:source] = uris unless uris.empty?
          content = docid_content
          type = docid_type
          if type.to_s.empty? && !docid_fallback.to_s.empty? &&
              content.to_s.empty?
            type = docid_fallback
          end
          if content.to_s.empty? && !docid_fallback.to_s.empty?
            content = docid_fallback
          end
          unless content.to_s.empty?
            attributes[:docidentifier] = [::Relaton::Bib::Docidentifier.new(
              type: type, content: content,
            )]
          end
          date_models = dates.filter_map do |date|
            value = date[:value].to_s.strip
            next if value.empty?

            citation_date(date[:type] || "published", value) ||
              ::Relaton::Bib::Date.new(type: date[:type] || "published",
                                       at: value)
          end
          attributes[:date] = date_models unless date_models.empty?
          contributors = contributor_groups.filter_map do |group|
            structured_contributor(group)
          end
          attributes[:contributor] = contributors unless contributors.empty?
          attributes[:language] = [language] unless language.to_s.empty?
          attributes
        end

        def structured_contributor_field(group, field, value)
          case field
          when "role"
            group[:role] = value unless value.to_s.empty?
          when "person.name.surname"
            group[:kind] = :person
            group[:surname] = value unless value.to_s.empty?
          when "person.name.completename"
            group[:kind] = :person
            group[:completename] = value unless value.to_s.empty?
          when "person.name.givenname", "person.name.forename",
               "person.name.given"
            group[:kind] = :person
            group[:forename] = value unless value.to_s.empty?
          when "person.name.initial", "person.name.formatted-initials"
            group[:kind] = :person
            group[:initial] = value unless value.to_s.empty?
          when "organization.name"
            group[:kind] = :organization
            group[:organization_name] = value unless value.to_s.empty?
          when "organization.abbreviation"
            group[:kind] = :organization
            group[:abbreviation] = value unless value.to_s.empty?
          when "organization.identifier.type"
            group[:kind] = :organization
            group[:identifier_type] = value unless value.to_s.empty?
          when "organization.identifier.id"
            group[:kind] = :organization
            group[:identifier_id] = value unless value.to_s.empty?
          end
        end

        def structured_contributor(group)
          role = ::Relaton::Bib::Contributor::Role.new(
            type: group[:role] || "author",
          )
          if group[:kind] == :organization ||
              group[:organization_name] || group[:abbreviation]
            name = group[:organization_name] || group[:value] ||
              group[:abbreviation]
            organization = ::Relaton::Bib::Organization.new(
              name: [::Relaton::Bib::TypedLocalizedString.new(
                content: name.to_s,
              )],
            )
            if group[:abbreviation]
              organization.abbreviation =
                ::Relaton::Bib::LocalizedString.new(
                  content: group[:abbreviation].to_s,
                )
            end
            if group[:identifier_id]
              organization.identifier <<
                ::Relaton::Bib::Organization::Identifier.new(
                  type: group[:identifier_type] || "uri",
                  content: group[:identifier_id].to_s,
                )
            end
            return ::Relaton::Bib::Contributor.new(
              role: [role], organization: organization,
            )
          end
          name = ::Relaton::Bib::FullName.new
          if group[:surname]
            name.surname = ::Relaton::Bib::LocalizedString.new(
              content: group[:surname].to_s,
            )
          end
          if group[:completename]
            name.completename = ::Relaton::Bib::LocalizedString.new(
              content: group[:completename].to_s,
            )
          end
          if group[:initial]
            name.formatted_initials = ::Relaton::Bib::LocalizedString.new(
              content: group[:initial].to_s,
            )
          end
          if group[:forename]
            name.forename << ::Relaton::Bib::FullNameType::Forename.new(
              content: group[:forename].to_s,
            )
          end
          ::Relaton::Bib::Contributor.new(
            role: [role],
            person: ::Relaton::Bib::Person.new(name: name),
          )
        end

        # Prefetches the Relaton records for +entries+ concurrently through
        # the Relaton database's async fetch queue. Each entry keeps its own
        # record for the +resolve+ call that follows; a record is consumed
        # there because resolving mutates the item.
        def prefetch(entries)
          pending = prefetch_entries(entries)
          return self if pending.empty?

          completed = Queue.new
          pending.each do |entry, ref|
            prefetch_async(ref, entry, completed)
          end
          pending.size.times do
            entry, record = completed.pop
            @prefetched[entry] = record
          end
          self
        end

        def resolve(entry)
          ref = reference(entry)
          fetched = self.class.sanitize_record(fetch(ref, entry))
          markup = self.class.entry_markup(entry,
                                         stem_renderer: @stem_renderer)
          if markup.nil? && !entry.ref_text.to_s.strip.empty?
            markup = self.class.text_markup(entry.ref_text.to_s)
          end
          item = fetched || from_citation(ref, markup)
          item.extend(::Metanorma::Document::ReferenceAnchor)
          annotations = Annotations.from_entry(entry)
          if annotations
            amend = ref.dig(:analyse_code, :amend)
            if item_title?(item) && !amend
              old_docids = stripped_docids(item)
              old_type = item.type.to_s
              item = ::Relaton::Bib::ItemData.new
              item.extend(::Metanorma::Document::ReferenceAnchor)
              annotations.apply(item, seeded_docids: old_docids)
              if item.type.to_s.empty? && !old_type.empty?
                item.type = old_type
              end
            else
              item.docidentifier = stripped_docids(item)
              annotations.apply(item)
            end
          end
          apply_usrlbl_docid(item, ref)
          code = ref[:analyse_code] || {}
          item.suppress_identifier = true if code[:dropid]
          item.hidden = true if code[:hidden]
          apply_biblio_tag_display(item, entry, manual: fetched.nil?)
          apply_entry_i18n(item)
          cleanup_empty_name_elements(item)
          anchor = entry.anchor_name.to_s
          unless anchor.empty?
            item.anchor = anchor
            item.id = "_#{Metanorma::Utils.random_uuid}"
            if Array(item.docidentifier).empty? &&
                entry.document_id.to_s.strip.empty?
              item.docidentifier = [docidentifier(anchor, nil)]
            end
          end
          apply_attachment(item, ref)
          add_abstract_paragraph_ids(item)
          item
        end

        def item_title?(item)
          Array(item.title).any? do |title|
            !title.content.to_s.empty?
          end
        end

        # The legacy emend_biblio_usrlbl cleanup: a citation's parenthesised
        # label (`(PDF/X series)ISO 15930`) becomes a metanorma docidentifier
        # immediately after the record's first docidentifier.
        def apply_usrlbl_docid(item, ref)
          usrlbl = ref[:usrlbl].to_s
          return if usrlbl.strip.empty?

          content = meta_code(usrlbl)
          docids = Array(item.docidentifier)
          return if docids.any? do |docid|
            docid.type.to_s == "metanorma" &&
              docid.content.to_s == content
          end

          docid = docidentifier(content, "metanorma")
          item.docidentifier =
            if docids.empty?
              [docid]
            else
              [docids.first, docid, *docids.drop(1)]
            end
        end

        # The legacy empty_element_cleanup drops empty text elements from a
        # record's person names; relaton-bib's initialized-empty forename
        # collection otherwise serializes `<forename .../>`.
        def cleanup_empty_name_elements(item)
          Array(item.contributor).each do |contributor|
            person = contributor.person
            next unless person

            cleanup_full_name(person.name)
          end
          Array(item.relation).each do |relation|
            cleanup_empty_name_elements(relation.bibitem) if relation.bibitem
          end
        end

        def cleanup_full_name(name)
          return unless name.is_a?(::Relaton::Bib::FullName)

          name.forename = Array(name.forename).reject do |value|
            localized_text_empty?(value)
          end
          name.prefix = Array(name.prefix).reject do |value|
            localized_text_empty?(value)
          end
          name.addition = Array(name.addition).reject do |value|
            localized_text_empty?(value)
          end
          %i[surname completename formatted_initials abbreviation].each do |field|
            value = name.public_send(field)
            name.public_send("#{field}=", nil) if localized_text_empty?(value)
          end
        end

        def localized_text_empty?(value)
          value.nil? || value.content.to_s.strip.empty?
        end

        def stripped_docids(item)
          Array(item.docidentifier).map do |docid|
            ::Relaton::Bib::Docidentifier.new(
              type: docid.type,
              content: docid.content.to_s,
              scope: docid.scope,
            )
          end
        end

        # The legacy attachment cleanup: an attachment-type reference is
        # hidden, its attachment URI resolved to the copied output file (or
        # the local path when data-URI embedding is off), and both the
        # attachment and citation URI carry the resolved location.
        def apply_attachment(item, ref)
          code = ref[:analyse_code] || {}
          return unless code[:type].to_s == "attachment"

          item.hidden = true
          if Array(item.docidentifier).any? { |docid| docid.type == "title" }
            item.docidentifier = Array(item.docidentifier).reject do |docid|
              docid.type == "title"
            end
          end
          uri = attachment_uri(code[:key].to_s)
          uris = [
            ::Relaton::Bib::Uri.new(type: "attachment", content: uri),
            ::Relaton::Bib::Uri.new(type: "citation", content: uri),
          ]
          item.source = Array(item.source) + uris
        end

        def attachment_uri(path)
          local = File.join(::Metanorma::Utils.localdir(@node), path)
          return "" unless File.exist?(local)

          if @node&.attr("data-uri-attachment") != "false"
            save_attachment(local)
          else
            attachment_location(local)
          end
        end

        def save_attachment(path)
          output_dir = @node&.attr("output_dir").to_s
          output_dir = "." if output_dir.empty?
          docname = @node&.attr("docname").to_s
          docname = File.basename(@node.attr("docfile").to_s, ".*") if
            docname.empty?
          attachments_dir = File.join(output_dir, "_#{docname}_attachments")
          FileUtils.mkdir_p(attachments_dir)
          filename = File.basename(path)
          if File.exist?(File.join(attachments_dir, filename))
            filename = "#{filename}_#{Metanorma::Utils.random_uuid}"
          end
          output_file = File.join(attachments_dir, filename)
          FileUtils.cp(path, output_file)
          location = attachment_location(output_file)
          datauri = Metanorma::Image.datauri(output_file, output_dir)
          content = datauri.to_s.scan(/.{1,60}/).map { |chunk| "#{chunk}\n" }.join
          @attachments << { name: location, content: content }
          location
        end

        def attachment_location(path)
          output_dir = @node&.attr("output_dir").to_s
          output_dir = "." if output_dir.empty?
          Pathname.new(File.expand_path(path))
            .relative_path_from(Pathname.new(File.expand_path(output_dir))).to_s
        end

        # `:biblio-tag-display: true` labels a reference with the
        # author-supplied display text of its citation entry: a manual
        # entry inserts it right after its docidentifiers, while a resolved
        # record appends it at the end of the bibitem.
        def apply_biblio_tag_display(item, entry, manual: false)
          return unless @node&.attr("biblio-tag-display") == "true"

          display = entry.document_id.to_s.strip
          return if display.empty?
          return if display.match?(/\A[\w-]+=/) ||
            display.match?(/\A(?:local-file\(|(?:repo|path|attachment):)/)

          display = bibliography_tag_display(display)
          return if display.empty? || display == entry.anchor_name.to_s

          docid = ::Relaton::Bib::Docidentifier.new(
            type: "biblio-tag-display", scope: "biblio-tag",
            content: display,
          )
          if manual
            if item.formattedref.nil?
              item.biblio_tag_display_after_docnumber = docid
            else
              item.docidentifier = Array(item.docidentifier) + [docid]
            end
          else
            item.biblio_tag_display = docid
          end
        end

        def bibliography_tag_display(display)
          if display.start_with?("(")
            balance, remainder = extract_balanced_parentheses(display)
            return "[#{balance}]" if balance
            display = remainder
          end
          %w(dropid hidden nofetch local-file amend nostatus).reduce(display) do |value, key|
            value.sub(/\A#{key}\((.+)\)\z/, "\\1")
          end
        end

        # The legacy bibitem_i18n cleanup supplies the document's language
        # and script to a reference item that carries neither.
        def apply_entry_i18n(item)
          language = Array(item.language)
          if language.empty?
            language = Array(@converter.lang || @node&.attr("language"))
            item.language = language unless language.empty?
          end
          script = Array(item.script)
          return unless script.empty?

          script = Array(@converter.script)
          if script.empty? && !language.empty?
            script = [::Metanorma::Utils.default_script(language.first)]
          end
          item.script = script unless script.empty?
        end

        # The legacy cleanup gives every paragraph outside bibdata a
        # generated id (para_cleanup), including paragraphs inside a
        # retrieved record's abstract markup.
        def add_abstract_paragraph_ids(item)
          Array(item.abstract).each do |abstract|
            content = abstract.content
            next unless content.is_a?(String) && content.include?("<p")

            abstract.content = abstract_paragraph_ids(content)
          end
          Array(item.relation).each do |relation|
            add_abstract_paragraph_ids(relation.bibitem) if relation.bibitem
          end
          item
        end

        def abstract_paragraph_ids(content)
          doc = Moxml.parse("<root>#{content}</root>", strict: false)
          doc.xpath("//p").each do |paragraph|
            next unless paragraph["id"].to_s.empty?

            paragraph["id"] = "_#{Metanorma::Utils.random_uuid}"
          end
          doc.root.children.to_xml
        end

        # The formatted reference content: the entry's typed inline children
        # rendered as the basicdoc markup the formattedref content carries
        # (an emphasised reference title becomes <em>...</em>), nil when the
        # entry carries only its flattened text.
        INLINE_MARKUP = {
          "bold" => "strong", "italic" => "em", "monospace" => "tt",
          "underline" => "underline", "strikethrough" => "strike",
          "subscript" => "sub", "superscript" => "sup",
        }.freeze

        def self.entry_markup(entry, stem_renderer: nil)
          children = Array(entry.children)
          return nil if children.empty?

          state = +""
          children.map do |child|
            entry_markup_node(child, state, stem_renderer: stem_renderer)
          end.join
        end

        # The legacy footnote cleanup numbers the document's footnotes in
        # document order, sharing a reference between footnotes with the
        # same content (ids excluded). A bibliography entry carries its
        # footnotes as markup on the Relaton title; number those against
        # the document's footnote signatures once the body has been built.
        def self.renumber_markup_footnotes(markup, seen)
          markup.to_s.gsub(%r{<fn\b[^>]*>.*?</fn>}m) do |fn|
            signature = markup_footnote_signature(fn)
            reference = seen[signature] ||= (seen.size + 1).to_s
            open_tag = fn[/\A<fn\b[^>]*>/]
            updated = open_tag.sub(/\breference="[^"]*"/,
                                   %(reference="#{reference}"))
            fn.sub(open_tag, updated)
          end
        end

        def self.markup_footnote_signature(fn)
          inner = fn.sub(/\A<fn\b[^>]*>/m, "").sub(%r{</fn>\z}m, "")
          inner.gsub(/\s+id="[^"]*"/, "").strip
        end

        def self.entry_markup_node(node, state = +"", stem_renderer: nil)
          case node
          when ::Ceradoc::CoreModel::TextContent
            text = formatted_text_state(node.text.to_s, state)
            state << text
            escape_markup(text)
          when ::Ceradoc::CoreModel::HardLineBreakElement
            "<br/>"
          when ::Ceradoc::CoreModel::InlineElement
            format = node.resolve_format_type
            return "" if format == "footnote" && state.strip.empty?
            if format == "stem" && stem_renderer
              piece = stem_renderer.call(node).to_s
              state << piece unless piece.empty?
              return piece
            end

            inner = entry_markup_inner(node, state,
                                       stem_renderer: stem_renderer)
            piece = if format == "link"
                      target = escape_markup(node.target.to_s)
                      link_text = node.target.to_s.sub(/\Amailto:/, "")
                      autolink =
                        node.attr("link-autolink").to_s == "true"
                      empty = inner.empty? ||
                        (autolink && formatted_plain(node) == link_text)
                      if empty
                        %(<link target="#{target}"/>)
                      else
                        %(<link target="#{target}">#{inner}</link>)
                      end
                    elsif format == "anchor"
                      id = "_#{Metanorma::Utils.random_uuid}"
                      %(<bookmark id="#{id}" anchor="#{escape_markup(node.target.to_s)}"/>)
                    elsif format == "footnote"
                      id = "_#{Metanorma::Utils.random_uuid}"
                      paragraph_id = "_#{Metanorma::Utils.random_uuid}"
                      %(<fn id="#{id}" reference="1"><p id="#{paragraph_id}">#{inner}</p></fn>)
                    elsif format == "span"
                      if entry_annotation_class(node) == "type"
                        ""
                      else
                        tag = entry_span_tag(node)
                        tag ? "<#{tag}>#{inner}</#{tag}>" : inner
                      end
                    elsif (tag = INLINE_MARKUP[format])
                      "<#{tag}>#{inner}</#{tag}>"
                    else
                      inner
                    end
            state << piece unless piece.empty?
            piece
          else
            text = formatted_text_state(node.to_s, state)
            state << text
            escape_markup(text)
          end
        end

        def self.formatted_plain(node)
          case node
          when ::Ceradoc::CoreModel::TextContent
            node.text.to_s
          when ::Ceradoc::CoreModel::InlineElement
            nested = Array(node.children)
            nested = Array(node.nested_elements) if nested.empty?
            return nested.map { |child| formatted_plain(child) }.join unless nested.empty?

            node.content.to_s
          else
            node.to_s
          end
        end

        SPAN_TAGS = {
          "smallcap" => "smallcap", "strike" => "strike",
          "underline" => "underline", "keyword" => "keyword",
        }.freeze

        def self.entry_span_tag(node)
          role = entry_annotation_class(node)
          SPAN_TAGS[role]
        end

        def self.entry_annotation_class(node)
          attr = Array(node.element_attributes).find do |item|
            %w[class positional].include?(item.name.to_s)
          end
          role = attr&.value.to_s.strip
          role.start_with?(".") ? role.delete_prefix(".") : role
        end

        def self.plain_text_of(node)
          case node
          when ::Ceradoc::CoreModel::TextContent
            node.text.to_s
          when ::Ceradoc::CoreModel::LinkElement
            nested = Array(node.children)
            nested = Array(node.nested_elements) if nested.empty?
            value = nested.empty? ? node.content.to_s :
              nested.map { |child| plain_text_of(child) }.join
            value.empty? ? node.target.to_s : value
          when ::Ceradoc::CoreModel::InlineElement
            nested = Array(node.children)
            nested = Array(node.nested_elements) if nested.empty?
            nested.empty? ? node.content.to_s :
              nested.map { |child| plain_text_of(child) }.join
          else
            node.to_s
          end
        end

        def self.entry_markup_inner(node, state = +"", stem_renderer: nil)
          nested = Array(node.children)
          nested = Array(node.nested_elements) if nested.empty?
          unless nested.empty?
            return nested.map do |child|
              entry_markup_node(child, state, stem_renderer: stem_renderer)
            end.join
          end

          text = formatted_text_state(node.content.to_s, state)
          state << text
          escape_markup(text)
        end

        def self.formatted_text_state(text, state)
          decoded = ::Metanorma::Utils.unescape_html(
            text.to_s.gsub("&amp;amp;", "&amp;"),
          )
          decoded = replace_builtin_attributes(decoded)
          if state.to_s.match?(/\S\z/) && decoded.start_with?('"')
            decoded = "”#{decoded[1..]}"
          end
          if ::Metanorma::Utils::SmartFormat.triggers?(decoded)
            ::Metanorma::Utils::SmartFormat.apply(decoded)
          else
            decoded
          end
        end

        def self.replace_builtin_attributes(text)
          ::Metanorma::Document::Builder::BUILTIN_ATTRIBUTES.reduce(text) do |out, (name, value)|
            out.gsub("{#{name}}", value)
          end
        end

        def self.formatted_text(text)
          decoded = ::Metanorma::Utils.unescape_html(text.to_s.gsub("&amp;amp;", "&amp;"))
          ::Metanorma::Utils::SmartFormat.triggers?(decoded) ?
            ::Metanorma::Utils::SmartFormat.apply(decoded) : decoded
        end

        URL = %r{(?:https?|file|ftp|irc)://[^\s\[\]<>"]+(?<![.,;:!?)\]])}.freeze
        private_constant :URL

        def self.text_markup(text)
          escaped = escape_markup(formatted_text(text))
          return nil if escaped.empty?

          escaped.gsub(URL) { |url| %(<link target="#{url}"/>) }
        end

        def self.escape_markup(text)
          text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
        end

        private

        def reference(entry)
          ref = Citation.new(entry, @converter).to_h
          ref[:code] &&= @converter.supply_ref_prefix(ref[:code])
          ref[:ord] = 0
          if (cutoff = @converter.biblio_cutoff(@node))
            ref[:publication_date_before] = cutoff
          end
          ref
        end

        def prefetch_entries(entries)
          seen = {}.compare_by_identity
          Array(entries).each_with_object([]) do |entry, pending|
            next if seen[entry]

            seen[entry] = true
            ref = reference(entry)
            next if @converter.unfetchable_ref_code?(ref)

            pending << [entry, ref]
          end
        end

        def prefetch_async(ref, entry, completed)
          db.fetch_async(ref[:code], ref[:year], ref) do |record|
            completed << [entry, record]
          end
        rescue StandardError
          completed << [entry, nil]
        end

        def fetch(ref, entry = nil)
          return nil if @converter.unfetchable_ref_code?(ref)

          if entry && @prefetched.key?(entry)
            return fetched_record(@prefetched.delete(entry), ref)
          end
          fetched_record(fetch_record(ref), ref)
        end

        def fetch_record(ref)
          db.fetch(ref[:code], ref[:year], ref)
        rescue StandardError => e
          e
        end

        def fetched_record(record, ref)
          case record
          when ::Relaton::RequestError
            @converter.log.add("STANDOC_40", nil, params: [ref[:code]])
            nil
          when StandardError
            # An unreadable database answer leaves the reference unretrieved.
            nil
          else
            record
          end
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
        def from_citation(ref, markup = nil)
          return unfetched_citation(ref, markup) if ref[:process].to_i.zero?

          title_text = markup ? reference_title(markup) : reference_text(ref[:text].to_s)
          attributes = {
            type: "standard",
            docidentifier: citation_identifiers(ref),
            docnumber: citation_docnumber(ref),
            date: citation_dates(ref),
            contributor: citation_publishers(citation_code(ref)),
            language: Array(@converter.lang),
            script: Array(@converter.script),
          }.compact
          unless title_text.to_s.strip.empty?
            attributes[:title] = [citation_title(title_text)]
          end
          ::Relaton::Bib::ItemData.new(**attributes)
        end

        def citation_docnumber(ref)
          code = ref[:match_code].to_s
          return nil if code.strip.empty?

          number = ::Metanorma::Utils.unescape_html(code)
            .sub(/\A[^\d]*/, "")
          number.empty? ? nil : number
        end

        # The legacy reference renderer's record for a citation the database
        # has no record for: the formatted reference text, the citation's
        # identifiers and document number, the document's language and script.
        def unfetched_citation(ref, markup = nil)
          code = ref[:analyse_code] || {}
          year = unfetched_year(code[:id])
          item = ::Relaton::Bib::ItemData.new(
            formattedref: ::Metanorma::Document::FormattedReference.new(
              format: "application/x-isodoc+xml",
              content: markup || formattedref_text(ref[:text]),
            ),
            docidentifier: unfetched_identifiers(ref),
            docnumber: unfetched_docnumber(code),
            date: [citation_date("published", year)].compact,
            language: Array(@converter.lang),
            script: Array(@converter.script),
          )
          item.schema_version = nil
          item
        end

        def formattedref_text(text)
          decoded = self.class.formatted_text(text)
          return no_information_available if decoded.strip.empty?

          decoded
        end

        def no_information_available
          ::Metanorma::Document::Builder::Labels.default.label(
            "no_information_available", language: @node&.attr("language")
          ) || "[NO INFORMATION AVAILABLE]"
        end

        def unfetched_identifiers(ref)
          code = ref[:analyse_code] || {}
          values = [ref[:match_usrlbl], code[:usrlabel]]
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
          elsif no_isobib? || %w(attachment repo path).include?(codetype.to_s) ||
              /\A\d+\z/.match?(value.strip)
            docidentifier(strip_nofetch(value), nil)
          else
            idtype, = route_identifier(value)
            docidentifier(strip_nofetch(value), idtype)
          end
        end

        # The legacy reference renderer reads the docidentifier type from the
        # Relaton database; with bibliographic lookups disabled (`:no-isobib:`)
        # there is no database, so a citation identifier stays untyped.
        def no_isobib?
          @node.attr?("no-isobib")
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

        def citation_title(text)
          ::Relaton::Bib::Title.new(format: "text/plain", content: text)
        end

        def reference_text(text)
          ::Metanorma::Utils.unescape_html(text.gsub("&amp;amp;", "&amp;"))
            .sub(%r{\A<em>(.*)</em>\z}m, "\\1")
        end

        # The legacy reference cleanup strips the outer emphasis of an
        # italicised reference title: the formattedref template adds the
        # title emphasis itself.
        def reference_title(markup)
          markup.to_s.sub(/\A<em>(.*)<\/em>/, '\1')
        end

        def citation_identifiers(ref)
          code = ref[:analyse_code] || {}
          [ref[:match_usrlbl], code[:usrlabel], citation_code(ref)]
            .filter_map { |id| document_identifier(id) }
        end

        def citation_code(ref)
          code = ref[:match_code].to_s
          year = ref[:match_year]
          year ? "#{code}:#{year}" : code
        end

        # The identifier as its citation states it: a metanorma label, a bare
        # number, or a standard code the Relaton registry routes to its flavor
        # (the content is the flavor's Pubid identifier).
        def document_identifier(code)
          code = code.to_s
          return if code.strip.empty?

          if /\A\[\d+\]\z/.match?(code) || /\A\(.+\)/.match?(code)
            docidentifier(meta_code(code), "metanorma")
          elsif /\A\d+\z/.match?(code.strip)
            docidentifier(code, nil)
          elsif no_isobib?
            docidentifier(strip_nofetch(code), nil)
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
          case ref[:process]
          when 2
            [citation_date("published", "--")]
          when 3
            if ref[:year].to_s == "--" || ref[:match_year].to_s == "--"
              [citation_date("published", "--")]
            else
              [citation_date("published", ref[:year] || ref[:match_year])].compact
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

        # The publisher organizations the citation code names, from its code
        # prefix: the legacy iso_publisher cleanup writes each prefix through
        # the flavor's organization map, so an abbreviation (ISO, IEC) comes
        # out with its full name and abbreviation, and an unknown prefix keeps
        # the prefix as its name without an abbreviation.
        def citation_publishers(code)
          prefix = code.to_s.sub(/(?<! ) .*$/, "")
          prefix.split("/").filter_map do |abbreviation|
            stamp = abbreviation.strip
            next if stamp.empty?

            name, abbr = publisher_organization(stamp)
            organization = ::Relaton::Bib::Organization.new(
              name: [::Relaton::Bib::TypedLocalizedString.new(content: name)],
            )
            unless abbr.to_s.empty?
              organization.abbreviation =
                ::Relaton::Bib::LocalizedString.new(content: abbr)
            end
            ::Relaton::Bib::Contributor.new(
              role: [::Relaton::Bib::Contributor::Role.new(type: "publisher")],
              organization: organization,
            )
          end
        rescue StandardError
          []
        end

        def publisher_organization(stamp)
          map = organization_abbreviations
          name = map.invert[stamp] || stamp
          [name, map[name]]
        end

        def organization_abbreviations
          @converter.org_abbrev || {}
        rescue StandardError
          {}
        end
      end
    end
  end
end

require_relative "bibliography/annotations"
