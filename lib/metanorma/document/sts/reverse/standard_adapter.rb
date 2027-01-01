# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Reverse
        # Normalized read view over the sts-ruby typed standard model.
        #
        # The NISO STS standard carries its bibliographic metadata in
        # <std-meta> (MetadataStd), ISO STS in <iso-meta> (MetadataIso);
        # both expose the same title-wrap / std-ident / pub-date
        # surface. This adapter hides the shape differences from the
        # builders, and never looks at raw XML: every read goes through
        # the typed attributes.
        class StandardAdapter
          attr_reader :context, :standard

          def initialize(context)
            @context = context
            @standard = context.standard
          end

          def front
            standard.front
          end

          def body
            standard.body
          end

          def back
            standard.back
          end

          # The bibliographic metadata block: <std-meta> when present,
          # else <iso-meta>.
          def meta
            return @meta if defined?(@meta)

            @meta = first_present(field(front, :std_meta),
                                  field(front, :iso_meta))
          end

          # The main document title as plain text.
          def title
            wraps = Array(field(meta, :title_wrap))
            wraps.each do |wrap|
              text = TextExtractor.text(wrap).strip
              return text unless text.empty?
            end
            nil
          end

          # The document designation (e.g. "ISO 123"), or nil.
          def identifier
            text = from_std_ident || from_doc_ident || from_std_ref
            present?(text) ? text.to_s.strip : nil
          end

          # Identifier scheme (the std-ident originator, e.g. "ISO").
          def identifier_type
            ident = field(meta, :std_ident)
            originator = field(ident, :originator)
            present?(originator) ? originator.to_s.strip : nil
          end

          # Language code ("en" fallback).
          def language
            raw = Array(field(meta, :content_language)).first
            raw ||= field(field(meta, :doc_ident), :language)
            raw ||= field(standard, :lang)
            code = raw.to_s.strip
            code.match?(/\A[A-Za-z]{2}([-_][A-Za-z]{2,4})?\z/) ? code : "en"
          end

          # Publication year as a four-digit string, or nil.
          def publication_year
            extract_year(field(meta, :pub_date)) ||
              first_meta_date_year ||
              extract_year(Array(field(meta, :release_date)).first)
          end

          def first_meta_date_year
            Array(field(meta, :meta_date)).filter_map do |date|
              extract_year(date)
            end.first
          end

          # Ordered body children of the typed STS body.
          def body_children
            children(body)
          end

          # Ordered back-matter children of the typed STS back.
          def back_children
            children(back)
          end

          # Ordered children of any parsed STS node (strings skipped).
          def children(node)
            return [] if node.nil?

            collected = []
            node.each_mixed_content do |item|
              next if item.is_a?(String)

              collected << item unless item.nil?
            end
            collected
          end

          private

          # Read +name+ off a typed model, nil when the model is nil or
          # does not declare that attribute (the std-meta/iso-meta
          # shapes differ).
          def field(obj, name)
            return nil if obj.nil?
            return nil unless obj.is_a?(Lutaml::Model::Serializable)
            return nil unless obj.class.attributes.key?(name)

            obj.public_send(name)
          end

          def first_present(*values)
            values.find { |value| present?(value) }
          end

          def present?(value)
            return false if value.nil?
            return true if value.is_a?(Lutaml::Model::Serializable)

            !value.to_s.strip.empty?
          end

          def from_std_ident
            ident = field(meta, :std_ident)
            return nil if ident.nil?

            std_id_text(ident) || composed_std_ident(ident)
          end

          def std_id_text(ident)
            Array(field(ident, :std_id_group)).each do |group|
              Array(field(group, :std_id)).each do |sid|
                text = TextExtractor.text(sid).strip
                return text unless text.empty?
              end
            end
            nil
          end

          def composed_std_ident(ident)
            parts = ident_parts(ident)
            parts.empty? ? nil : parts.join(" ")
          end

          def ident_parts(ident)
            [identifier_originator(ident), identifier_doc_type(ident),
             identifier_number(ident)].compact
          end

          def identifier_originator(ident)
            originator = field(ident, :originator)
            originator.to_s.strip if present?(originator)
          end

          def identifier_doc_type(ident)
            doc_type = field(ident, :doc_type)
            doc_type.to_s.upcase if document_type_part?(doc_type)
          end

          def identifier_number(ident)
            number = [field(ident, :doc_number),
                      field(ident, :part_number)].compact.join("-")
            number unless number.empty?
          end

          def document_type_part?(doc_type)
            text = doc_type.to_s.strip
            !text.empty? && text.casecmp("standard") != 0
          end

          def from_doc_ident
            doc = field(meta, :doc_ident)
            return nil if doc.nil?

            first_present(field(doc, :urn), field(doc, :proj_id))
          end

          def from_std_ref
            ref = Array(field(meta, :std_ref)).first
            first_present(field(ref, :value), field(meta, :doc_ref))
          end

          def extract_year(value)
            return nil if value.nil?

            if value.is_a?(Lutaml::Model::Serializable)
              direct = first_present(field(value, :year),
                                     field(value, :iso_8601_date))
              return year_digits(direct) if direct
            end
            year_digits(TextExtractor.text(value))
          end

          def year_digits(value)
            match = value.to_s.match(/\b(\d{4})\b/)
            match && match[1]
          end
        end
      end
    end
  end
end
