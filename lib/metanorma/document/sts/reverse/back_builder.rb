# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Reverse
        # Builds the Metanorma <bibliography> from the STS back matter:
        # each STS <ref-list> becomes a <references> section whose
        # <ref> entries become <bibitem> entries.
        class BackBuilder < Builder
          def build
            sections = reference_sections
            return nil if sections.empty?

            Metanorma::Standoc::Document::Sections::BibliographySection
              .new do |bibliography|
                sections.each do |section|
                  bibliography.references section
                end
              end
          end

          private

          def reference_sections
            adapter.back_children.filter_map do |child|
              case child.class.name.split("::").last
              when "ReferenceList" then build_references(child)
              when "Section" then reference_section_of(child)
              end
            end
          end

          def reference_section_of(sec)
            ref_list = adapter.children(sec).find do |child|
              child.class.name.split("::").last == "ReferenceList"
            end
            ref_list ? build_references(ref_list) : nil
          end

          def build_references(node)
            Metanorma::Standoc::Document::Sections::StandardReferencesSection
              .new do |refs|
                id = field(node, :id)
                refs.id = id if present?(id)
                refs.normative = normative?(node)
                append_title(refs, node)
                append_paragraphs(refs, node)
                append_entries(refs, node)
              end
          end

          def normative?(node)
            field(node, :content_type).to_s == "norm-refs"
          end

          def append_title(refs, node)
            title = inline_builder.title(field(node, :title))
            refs.title title if title
          end

          def append_paragraphs(refs, node)
            list_of(field(node, :paragraph)).each do |para|
              block = inline_builder.paragraph(para)
              refs.p block if block
            end
          end

          def append_entries(refs, node)
            list_of(field(node, :ref)).each do |ref|
              bibitem = build_bibitem(ref)
              refs.references bibitem if bibitem
            end
          end

          def build_bibitem(ref)
            Metanorma::Document::Components::BibData::BibliographicItem
              .new do |bib|
                id = field(ref, :id)
                bib.id = id if present?(id)
                append_docidentifier(bib, ref)
                append_formatted_ref(bib, ref)
              end
          end

          def append_docidentifier(bib, ref)
            std = list_of(field(ref, :std)).first
            identifier = std_identifier(std)
            return unless present?(identifier)

            bib.docidentifier Metanorma::Document::Relaton::DocumentIdentifier.new(
              id: identifier,
              primary: true,
            )
          end

          def append_formatted_ref(bib, ref)
            citation = citation_text(ref)
            return unless present?(citation)

            formatted = Metanorma::Document::Components::DataTypes::FormattedString
              .new do |entry|
                entry.value citation
              end
            bib.formatted_ref formatted
          end

          def citation_text(ref)
            text = TextExtractor.text(field(ref, :mixed_citation)).strip
            return text unless text.empty?

            text = TextExtractor.text(field(ref, :element_citation)).strip
            return text unless text.empty?

            std = list_of(field(ref, :std)).first
            TextExtractor.text(std).strip
          end

          def std_identifier(std)
            return nil if std.nil?

            from_std_ref(std) || from_std_id(std) || from_content(std)
          end

          def from_std_ref(std)
            ref = list_of(field(std, :std_ref)).first
            value = field(ref, :value)
            return value.to_s.strip if present?(value)

            text = TextExtractor.text(ref).strip
            text.empty? ? nil : text
          end

          def from_std_id(std)
            direct = field(std, :std_id)
            return direct.to_s.strip if present?(direct)

            list_of(field(std, :std_id_group)).each do |group|
              list_of(field(group, :std_id)).each do |std_id|
                text = TextExtractor.text(std_id).strip
                return text unless text.empty?
              end
            end
            nil
          end

          def from_content(std)
            text = TextExtractor.text(std).strip
            return text unless text.empty?

            title = field(std, :title)
            present?(title) ? title.to_s.strip : nil
          end
        end
      end
    end
  end
end
