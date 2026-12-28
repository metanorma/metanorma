# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Reverse
        # Builds the Metanorma bibdata from the STS front matter: title,
        # document identifier, language and publication year.
        class FrontBuilder < Builder
          def build
            Metanorma::Document::Components::BibData::BibliographicItem
              .new do |bib|
                bib.type_attr = "standard"
                append_title(bib)
                append_identifier(bib)
                append_language(bib)
                append_date(bib)
              end
          end

          private

          def append_title(bib)
            title = adapter.title
            return unless present?(title)

            typed = Metanorma::Document::Relaton::TypedTitleString.new do |t|
              t.type = "main"
              t.language = adapter.language
              t.content title
            end
            bib.title typed
          end

          def append_identifier(bib)
            identifier = adapter.identifier
            return unless present?(identifier)

            bib.docidentifier Metanorma::Document::Relaton::DocumentIdentifier.new(
              id: identifier,
              type: adapter.identifier_type,
              primary: true,
            )
          end

          def append_language(bib)
            bib.language Metanorma::Document::Components::DataTypes::Iso639Code.new(
              value: adapter.language,
            )
          end

          def append_date(bib)
            year = adapter.publication_year
            return unless present?(year)

            bib.date Metanorma::Document::Relaton::BibliographicDate.new(
              type: "published",
              text: year,
            )
          end
        end
      end
    end
  end
end
