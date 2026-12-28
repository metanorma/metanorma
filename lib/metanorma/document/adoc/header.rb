# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Reads a bibdata model into the document header: the document title
      # and the AsciiDoc document-attribute entries (doctype, docnumber,
      # edition, language, script, revdate, copyright-year, status,
      # authors, organization, keywords).
      #
      # Flavor-specific attributes plug in through the :flavor_attributes
      # option — a callable taking the bibdata model and returning a hash
      # of extra attribute entries; no flavor mappings ship here.
      class Header
        DATE_TYPE_ORDER = %w[updated revised published].freeze

        def initialize(inlines, bibdata, options = {})
          @inlines = inlines
          @bibdata = bibdata
          @options = options
        end

        def title
          titles = Fields.array(@bibdata, :title)
          preferred = main_title(titles) || titles.first
          string(preferred) || string(Fields.fetch(@bibdata, :docnumber)) ||
            docidentifier
        end

        # [[key, value], ...] document attribute entries in a stable order.
        def entries
          return [] if @bibdata.nil?

          attrs = base_attributes
          apply_flavor_attributes(attrs)
          attrs.to_a
        end

        private

        def main_title(titles)
          titles.find { |title| Fields.fetch(title, :type).to_s == "main" }
        end

        def base_attributes
          bibliographic_attributes
            .merge(contributor_attributes)
            .merge(status_attributes)
        end

        def bibliographic_attributes
          values = {
            "doctype" => doctype, "docnumber" => docnumber,
            "edition" => field(:edition),
            "language" => first(@bibdata, :language),
            "script" => first(@bibdata, :script),
            "revdate" => revdate,
            "copyright-year" => copyright_year, "keywords" => keywords
          }
          compact_strings(values)
        end

        def contributor_attributes
          compact_strings("authors" => authors,
                          "organization" => organization)
        end

        def status_attributes
          compact_strings("status" => status_value(:stage),
                          "substage" => status_value(:substage))
        end

        def compact_strings(values)
          values.each_with_object({}) do |(key, value), attrs|
            text = string(value)
            attrs[key] = text if text
          end
        end

        def apply_flavor_attributes(attrs)
          hook = @options[:flavor_attributes]
          return unless hook

          Array(hook.call(@bibdata)).each do |key, value|
            text = string(value)
            attrs[key.to_s] = text if text
          end
        end

        def field(name)
          Fields.fetch(@bibdata, name)
        end

        def first(node, name)
          Fields.array(node, name).first
        end

        # Plain text of a bibdata value model; nil when it carries none.
        def string(value)
          return nil if value.nil?

          text = Inlines.squeeze(@inlines.text_of(value))
          text.empty? ? nil : text
        end

        def doctype
          string(field(:type)) || string(field(:type_attr)) || ext_doctype
        end

        def ext_doctype
          ext = field(:ext)
          ext ? string(Fields.fetch(ext, :doctype)) : nil
        end

        def docnumber
          string(field(:docnumber)) || docidentifier
        end

        def docidentifier
          identifiers = Fields.array(@bibdata, :docidentifier)
          return nil if identifiers.empty?

          primary = identifiers.find do |id|
            Fields.fetch(id, :primary) == true
          end || identifiers.first
          string(Fields.fetch(primary, :id))
        end

        def revdate
          dates = Fields.array(@bibdata, :date)
          date = DATE_TYPE_ORDER
            .filter_map { |type| date_by_type(dates, type) }.first ||
            dates.first
          date ? date_string(date) : nil
        end

        def date_by_type(dates, type)
          dates.find { |date| Fields.fetch(date, :type).to_s == type }
        end

        def date_string(date)
          %i[on from to].each do |name|
            text = string(Fields.fetch(date, name))
            return text if text
          end
          string(Fields.fetch(date, :text))
        end

        def copyright_year
          from = Fields.array(@bibdata, :copyright)
            .filter_map { |c| string(Fields.fetch(c, :from)) }.first
          return nil if from.nil?

          match = from.match(/\b\d{4}\b/)
          match ? match[0] : from
        end

        def status_value(name)
          status = field(:status)
          status ? string(first(status, name)) : nil
        end

        def authors
          contributors = Fields.array(@bibdata, :contributor)
          names = contributors.filter_map do |contributor|
            person_name_for(contributor)
          end
          names.empty? ? nil : names.join(", ")
        end

        def person_name_for(contributor)
          return nil unless roles(contributor).include?("author")

          person = Fields.fetch(contributor, :person)
          person ? person_name(person) : nil
        end

        def roles(contributor)
          Fields.array(contributor, :role).map do |role|
            Fields.fetch(role, :type).to_s
          end
        end

        def person_name(person)
          name = Fields.fetch(person, :name)
          return nil if name.nil?

          string(Fields.fetch(name, :completename)) || composed_name(name)
        end

        def composed_name(name)
          given = string(first(name, :forename)) ||
            string(first(name, :initials))
          parts = [given, string(Fields.fetch(name, :surname))].compact
          parts.empty? ? nil : parts.join(" ")
        end

        def organization
          candidates = Fields.array(@bibdata, :contributor).filter_map do |c|
            org = Fields.fetch(c, :organization)
            [roles(c), org] if org
          end
          return nil if candidates.empty?

          publisher = candidates.find do |roles, _org|
            roles.include?("publisher")
          end
          organization_name((publisher || candidates.first).last)
        end

        def organization_name(org)
          string(first(org, :name)) || string(Fields.fetch(org, :abbreviation))
        end

        def keywords
          values = Fields.array(@bibdata, :keyword).filter_map do |keyword|
            string(keyword)
          end
          values.empty? ? nil : values.join(", ")
        end
      end
    end
  end
end
