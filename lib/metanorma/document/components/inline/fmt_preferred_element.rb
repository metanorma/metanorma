# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class FmtPreferredElement < Lutaml::Model::Serializable
          include RenderedDisplay

          attribute :p, "Metanorma::Document::Components::Paragraphs::ParagraphBlock",
                    collection: true
          attribute :semx, "Metanorma::Document::Components::Inline::SemxElement",
                    collection: true
          # ITU puts the term's source citation beside the designation.
          attribute :fmt_termsource,
                    "Metanorma::Document::Components::Inline::FmtTermsourceElement",
                    collection: true

          xml do
            element "fmt-preferred"
            ordered
            map_element "p", to: :p
            map_element "semx", to: :semx
            map_element "fmt-termsource", to: :fmt_termsource
          end
        end
      end
    end
  end
end
