# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # ceradoc-adoc 2.0.57, loaded with ceradoc 3.0.18 (the version a
      # fresh bundle resolves inside the range the gemspec supports),
      # serialises bibliography anchors and entries differently from
      # ceradoc 3.0.23: it calls +#to_adoc+ on the String anchor, omits
      # the newline after [bibliography], and omits the separator before
      # an entry's text. Bring the serializer to the 3.0.23 output the
      # Adoc specs pin.
      module BibliographySerializerCompat
        def self.install!
          bibliography =
            Ceradoc::AsciiDoc::Serializer::Serializers::Bibliography
          bibliography.prepend(BibliographySerializer) unless
            bibliography.ancestors.include?(BibliographySerializer)
          entry =
            Ceradoc::AsciiDoc::Serializer::Serializers::BibliographyEntry
          entry.prepend(BibliographyEntrySerializer) unless
            entry.ancestors.include?(BibliographyEntrySerializer)
        end

        module BibliographySerializer
          def to_adoc(model, _options = {})
            @model = model
            anchor = gen_anchor
            adoc = anchor.empty? ? +"" : "#{anchor}\n"
            adoc << "[bibliography]\n"
            adoc << "== #{@model.title}\n\n"
            append_entries(adoc)
          end

          private

          def gen_anchor
            @model.anchor.to_s
          end

          def append_entries(adoc)
            @model.entries&.each do |entry|
              serialized = entry.to_adoc.to_s
              adoc << serialized
              adoc << "\n" unless serialized.end_with?("\n")
            end
            adoc
          end
        end

        module BibliographyEntrySerializer
          def to_adoc(model, _options = {})
            adoc = "* [[[#{model.anchor_name}"
            adoc << ",#{model.document_id}" if model.document_id
            adoc << "]]]"
            adoc << entry_text(model)
            adoc << (model.line_break || "\n")
            adoc
          end

          private

          def entry_text(model)
            text = serialize_children(model.ref_text) if model.ref_text
            return "" if text.to_s.empty?

            ", #{text}"
          end
        end
      end
    end
  end
end
