# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Bibliography
        # The `span:key[value]` annotations on an annotated bibliography
        # entry (`* [[[anchor,display]]]` followed by span annotations):
        # the data model behind the legacy SpansToBibitem cleanup, which
        # reads the annotation spans and populates the Relaton record
        # fields. The annotation spans are typed CoreModel SpanElements;
        # this class maps them to Relaton models without serializing XML.
        class Annotations
          CORE = ::Ceradoc::CoreModel

          def self.from_entry(entry)
            spans = Array(entry.children).select do |child|
              child.is_a?(CORE::SpanElement) && !annotation_class(child).empty?
            end
            spans.empty? ? nil : new(spans)
          end

          def self.annotation_class(node)
            attribute = Array(node.element_attributes).find do |item|
              %w[class positional].include?(item.name.to_s)
            end
            attribute&.value.to_s.strip.sub(/\A\./, "")
          end

          def initialize(spans)
            @type = nil
            @title = nil
            @abstract = nil
            @series = nil
            @pubplace = nil
            @edition = nil
            @version = nil
            @language = nil
            @script = nil
            @locale = nil
            @in = {}
            @docids = []
            @uris = []
            @dates = []
            @contributors = []
            @notes = []
            @classifications = []
            @keywords = []
            @depictions = []
            @extent = {}
            spans.each { |span| add_span(span) }
            defaults
            host_rearrange
          end

          def apply(item, seeded_docids: nil)
            apply_type(item)
            apply_title(item)
            apply_uris(item)
            apply_docids(item, seeded_docids)
            apply_dates(item)
            apply_contributors(item)
            apply_edition(item)
            apply_version(item)
            apply_notes(item)
            apply_i18n(item)
            apply_abstract(item)
            apply_series(item)
            apply_place(item)
            apply_host(item)
            apply_extent(item)
            apply_classifications(item)
            apply_keywords(item)
            apply_depictions(item)
            item
          end

          private

          def add_span(span)
            class_name = self.class.annotation_class(span)
            key, type = class_name.split(".", 2)
            case key
            when "uri", "docid", "classification", "keyword"
              value = plain_value(span)
              case key
              when "uri" then @uris << { type: type, value: value }
              when "docid" then @docids << { type: type, value: value }
              when "classification"
                @classifications << { type: type, value: value }
              when "keyword" then @keywords << { value: value }
              end
            when "date"
              @dates << { type: type || "published", value: plain_value(span) }
            when "pages", "volume", "issue"
              @extent[key.to_sym] ||= []
              @extent[key.to_sym] << plain_value(span)
            when "pubplace", "title", "type", "series", "edition", "version",
                "abstract", "language", "script", "locale"
              instance_variable_set_scalar(key, plain_value(span))
            when "note"
              @notes << { type: type, markup: markup(span) }
            when "publisher"
              @contributors << { role: "publisher", entity: "organization",
                                 name: plain_value(span) }
            when "organization"
              @contributors << { role: type || "author",
                                 entity: "organization",
                                 name: plain_value(span) }
            when "fullname"
              @contributors << fullname_contributor(type, plain_value(span))
            when "surname", "initials", "givenname", "formatted-initials"
              contributor_part(key, type, plain_value(span), @contributors)
            when "in_title"
              @in[:title] = plain_value(span)
            when "in_publisher"
              (@in[:contributors] ||= []) << { role: "publisher",
                                               entity: "organization",
                                               name: plain_value(span) }
            when "in_organization"
              (@in[:contributors] ||= []) << { role: type || "author",
                                               entity: "organization",
                                               name: plain_value(span) }
            when "in_fullname"
              (@in[:contributors] ||= []) <<
                fullname_contributor(type, plain_value(span))
            when "in_surname", "in_initials", "in_givenname",
                "in_formatted-initials"
              list = (@in[:contributors] ||= [])
              contributor_part(key.delete_prefix("in_"), type,
                               plain_value(span), list)
            when "in_series"
              @in[:series] = plain_value(span)
            end
          end

          def instance_variable_set_scalar(key, value)
            case key
            when "type" then @type = value
            when "title" then @title = value
            when "abstract" then @abstract = value
            when "series" then @series = value
            when "pubplace" then @pubplace = value
            when "edition" then @edition = value
            when "version" then @version = value
            when "language" then @language = value
            when "script" then @script = value
            when "locale" then @locale = value
            end
          end

          def defaults
            return unless @language && !@script

            @script = ::Metanorma::Utils.default_script(@language)
          end

          def host_rearrange
            return unless @in[:title]

            @in[:docids] = []
            @in[:uris] = []
            @in[:dates] = []
            @in[:contributors] ||= []
            @in[:notes] = []
            @in[:classifications] = []
            @in[:keywords] = []
            @in[:depictions] = []
            @in[:extent] = {}
            @in[:type] = "misc"
            @in[:series] = @series if @series
            @series = nil
            if @type.to_s.start_with?("in")
              @in[:type] = @type.sub(/\Ain/, "")
            end
          end

          def fullname_contributor(type, value)
            parts = value.gsub(/\.(?=\p{Alpha})/, ". ").split(" ")
            out = { role: type || "author", entity: "person",
                    surname: parts[-1] }
            if parts.size > 1 && parts[0..-2].all? { |part| part.end_with?(".") }
              out[:"formatted-initials"] = parts[0..-2].join(" ")
            else
              out[:givenname] = parts[0..-2]
            end
            out
          end

          def contributor_part(key, type, value, contributors)
            key = "formatted-initials" if key == "initials"
            if new_contributor?(key, type, contributors)
              contributors << { role: type || "author", entity: "person" }
            end
            current = contributors.last
            if multiple_givennames?(key, current)
              current[:givenname] = [current[:givenname], value].flatten
            else
              current[key.to_sym] = value
            end
          end

          def new_contributor?(key, type, contributors)
            return true if contributors.empty?

            last = contributors.last
            last[:entity] == "organization" || last[:role] != (type || "author") ||
              (key == "surname" && last[:surname])
          end

          def multiple_givennames?(key, contributor)
            return false unless %w[formatted-initials givenname].include?(key)

            existing = contributor[:"formatted-initials"] || contributor[:givenname]
            return false unless existing

            if contributor[:"formatted-initials"]
              contributor[:givenname] = contributor[:"formatted-initials"]
              contributor.delete(:"formatted-initials")
            end
            true
          end

          def plain_value(span)
            value = Bibliography.plain_text_of(span)
            Bibliography.formatted_text(value)
          end

          def markup(span)
            Bibliography.entry_markup_inner(span)
          end

          def apply_type(item)
            item.type = @type if @type && !@type.empty?
          end

          def apply_title(item)
            return if @title.nil? || @title.empty?

            item.title = [::Relaton::Bib::Title.new(content: @title)]
          end

          def apply_uris(item)
            return if @uris.empty?

            uris = @uris.map do |entry|
              ::Relaton::Bib::Uri.new(type: entry[:type], content: entry[:value])
            end
            item.source = Array(item.source) + uris
          end

          def apply_docids(item, seeded_docids = nil)
            return if @docids.empty? && seeded_docids.nil?

            added = @docids.map do |entry|
              ::Relaton::Bib::Docidentifier.new(type: entry[:type],
                                                content: entry[:value])
            end
            existing = seeded_docids || Array(item.docidentifier)
            if added.empty?
              item.docidentifier = existing
              return
            end
            keys = added.map { |docid| docid.type.to_s.upcase }
            existing.each do |docid|
              index = keys.index(docid.type.to_s.upcase)
              if index
                added[index].type = docid.type
              else
                added << docid
              end
            end
            item.docidentifier = added
          end

          def apply_dates(item)
            return if @dates.empty?

            dates = @dates.map do |entry|
              date = date_value(entry[:value])
              ::Relaton::Bib::Date.new(type: entry[:type], **date)
            end
            item.date = Array(item.date) + dates
          end

          def date_value(value)
            if /[-–](?=\d{4})/.match?(value)
              from, to = value.split(/[-–](?=\d{4})/, 2)
              { from: from, to: to }
            else
              { at: value }
            end
          end

          def apply_contributors(item)
            return if @contributors.empty?

            item.contributor = Array(item.contributor) +
              @contributors.map { |entry| contributor_model(entry) }
          end

          def contributor_model(entry)
            role = ::Relaton::Bib::Contributor::Role.new(type: entry[:role])
            if entry[:entity] == "organization"
              organization = ::Relaton::Bib::Organization.new(
                name: [::Relaton::Bib::TypedLocalizedString.new(
                  content: entry[:name],
                )],
              )
              ::Relaton::Bib::Contributor.new(role: [role],
                                              organization: organization)
            else
              name = ::Relaton::Bib::FullName.new
              if entry[:"formatted-initials"]
                name.formatted_initials =
                  ::Relaton::Bib::LocalizedString.new(
                    content: entry[:"formatted-initials"],
                  )
              end
              Array(entry[:givenname]).each do |given|
                next if given.to_s.empty?

                name.forename << ::Relaton::Bib::FullNameType::Forename.new(
                  content: given,
                )
              end
              name.surname = ::Relaton::Bib::LocalizedString.new(
                content: entry[:surname].to_s,
              )
              person = ::Relaton::Bib::Person.new(name: name)
              ::Relaton::Bib::Contributor.new(role: [role], person: person)
            end
          end

          def apply_edition(item)
            return if @edition.nil? || @edition.empty?

            item.edition = ::Relaton::Bib::Edition.new(content: @edition)
          end

          def apply_version(item)
            return if @version.nil? || @version.empty?

            item.version = Array(item.version) +
              [::Relaton::Bib::Version.new(content: @version)]
          end

          def apply_notes(item)
            return if @notes.empty?

            notes = @notes.map do |entry|
              ::Relaton::Bib::Note.new(type: entry[:type], content: entry[:markup])
            end
            item.note = Array(item.note) + notes
          end

          def apply_i18n(item)
            item.language = [@language] if @language && !@language.empty?
            item.script = [@script] if @script && !@script.empty?
            item.locale = [@locale] if @locale && !@locale.empty?
          end

          def apply_abstract(item)
            return if @abstract.nil? || @abstract.empty?

            item.abstract = [::Relaton::Bib::Abstract.new(content: @abstract)]
          end

          def apply_series(item)
            return if @series.nil? || @series.empty?

            item.series = Array(item.series) +
              [::Relaton::Bib::Series.new(
                title: [::Relaton::Bib::Title.new(content: @series)],
              )]
          end

          def apply_place(item)
            return if @pubplace.nil? || @pubplace.empty?

            item.place = Array(item.place) +
              [::Relaton::Bib::Place.new(formatted_place: @pubplace)]
          end

          def apply_host(item)
            return if @in.empty? || @in[:title].nil? || @in[:title].empty?

            host = ::Relaton::Bib::ItemData.new(type: @in[:type])
            host.title = [::Relaton::Bib::Title.new(content: @in[:title])]
            host.source = Array(@in[:uris]).map do |entry|
              ::Relaton::Bib::Uri.new(type: entry[:type], content: entry[:value])
            end
            host.docidentifier = Array(@in[:docids]).map do |entry|
              ::Relaton::Bib::Docidentifier.new(type: entry[:type],
                                                content: entry[:value])
            end
            host.contributor = Array(@in[:contributors]).map do |entry|
              contributor_model(entry)
            end
            host.date = Array(@in[:dates]).map do |entry|
              ::Relaton::Bib::Date.new(type: entry[:type],
                                       **date_value(entry[:value]))
            end
            host.note = Array(@in[:notes]).map do |entry|
              ::Relaton::Bib::Note.new(type: entry[:type],
                                       content: entry[:markup])
            end
            if @in[:series]
              host.series = [::Relaton::Bib::Series.new(
                title: [::Relaton::Bib::Title.new(content: @in[:series])],
              )]
            end
            relation = ::Relaton::Bib::Relation.new(type: "includedIn",
                                                    bibitem: host)
            item.relation = Array(item.relation) + [relation]
          end

          def apply_extent(item)
            localities = []
            { volume: "volume", issue: "issue", pages: "page" }.each do |key, type|
              Array(@extent[key]).each do |value|
                parts = value.split(/[-–]/)
                localities << ::Relaton::Bib::Locality.new(
                  type: type, reference_from: parts[0],
                  reference_to: parts[1],
                )
              end
            end
            return if localities.empty?

            item.extent = Array(item.extent) +
              [::Relaton::Bib::Extent.new(locality: localities)]
          end

          def apply_classifications(item)
            return if @classifications.empty?

            values = @classifications.map do |entry|
              ::Relaton::Bib::Docidentifier.new(type: entry[:type],
                                                 content: entry[:value])
            end
            item.classification = Array(item.classification) + values
          end

          def apply_keywords(item)
            return if @keywords.empty?

            values = @keywords.map do |entry|
              ::Relaton::Bib::Keyword.new(
                vocab: ::Relaton::Bib::LocalizedString.new(
                  content: entry[:value],
                ),
              )
            end
            item.keyword = Array(item.keyword) + values
          end

          def apply_depictions(item)
            return if @depictions.empty?

            item.depiction = Array(item.depiction) + @depictions
          end
        end
      end
    end
  end
end
