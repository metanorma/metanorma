# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Lists
        # List item inside an ordered or unordered list.
        # Contains text content.
        class ListItem < Lutaml::Model::Serializable
          # An item may hold its inline content directly, with no paragraph.
          # The attributes declared below override the shared ones.
          include Metanorma::Document::Components::Inline::Vocabulary

          attribute :id, :string
          attribute :anchor, :string
          attribute :semx_id, :string
          attribute :original_id, :string
          attribute :text, "Metanorma::Document::Components::TextElements::TextElement",
                    collection: true
          attribute :content_text, :string, collection: true
          attribute :paragraphs, "Metanorma::Document::Components::Paragraphs::ParagraphBlock",
                    collection: true
          attribute :formula,
                    "Metanorma::Document::Components::AncillaryBlocks::FormulaBlock",
                    collection: true
          attribute :figure,
                    "Metanorma::Document::Components::AncillaryBlocks::FigureBlock",
                    collection: true
          attribute :unordered_lists,
                    UnorderedList,
                    collection: true
          attribute :ordered_lists,
                    OrderedList,
                    collection: true
          attribute :sourcecode,
                    "Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock",
                    collection: true
          attribute :sources,
                    "Metanorma::Document::Components::ReferenceElements::SourceElement",
                    collection: true
          attribute :dl,
                    "Metanorma::Document::Components::Lists::DefinitionList"
          attribute :example,
                    "Metanorma::Document::Components::AncillaryBlocks::ExampleBlock",
                    collection: true
          attribute :note,
                    "Metanorma::Document::Components::Blocks::NoteBlock",
                    collection: true
          attribute :termnote,
                    "Metanorma::Document::Components::Blocks::NoteBlock",
                    collection: true
          attribute :quote,
                    "Metanorma::Document::Components::MultiParagraph::QuoteBlock",
                    collection: true
          attribute :table,
                    "Metanorma::Document::Components::Tables::TableBlock",
                    collection: true
          attribute :fmt_source,
                    "Metanorma::Document::Components::Inline::FmtSourceElement", collection: true
          attribute :requirement,
                    "Metanorma::Document::Components::Blocks::RequirementModel",
                    collection: true
          attribute :recommendation,
                    "Metanorma::Document::Components::Blocks::RecommendationModel",
                    collection: true
          attribute :permission,
                    "Metanorma::Document::Components::Blocks::PermissionModel", collection: true
          # A warning or caution inside a list step.
          attribute :admonition,
                    "Metanorma::Document::Components::MultiParagraph::AdmonitionBlock",
                    collection: true
          attribute :passthrough,
                    "Metanorma::Document::Components::Blocks::Passthrough",
                    collection: true
          attribute :fmt_name, "Metanorma::Document::Components::Inline::FmtNameElement"
          # Presented inline content directly in the item, as in the index
          # entries isodoc writes ("term, <semx><fmt-xref>3.1</fmt-xref></semx>").
          attribute :semx, "Metanorma::Document::Components::Inline::SemxElement",
                    collection: true
          attribute :checkedcheckbox, :string
          attribute :uncheckedcheckbox, :string
          attribute :label, :string
          attribute :json_text, :string

          xml do
            element "li"
            mixed_content
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "semx-id", to: :semx_id
            map_attribute "original-id", to: :original_id
            map_attribute "checkedcheckbox", to: :checkedcheckbox
            map_attribute "uncheckedcheckbox", to: :uncheckedcheckbox
            map_attribute "label", to: :label
            map_content to: :content_text
            map_element "text", to: :text
            map_element "p", to: :paragraphs
            map_element "formula", to: :formula
            map_element "figure", to: :figure
            map_element "sourcecode", to: :sourcecode
            map_element "source", to: :sources
            map_element "dl", to: :dl
            map_element "example", to: :example
            map_element "note", to: :note
            # Term entries embed <termnote> (a note with an autonum label)
            # inside list items; a distinct attribute keeps each element's
            # own name on serialization (one attribute mapped from two
            # element names emits the value under both).
            map_element "termnote", to: :termnote
            map_element "quote", to: :quote
            map_element "table", to: :table
            map_element "admonition", to: :admonition
            map_element "passthrough", to: :passthrough
            map_element "ul", to: :unordered_lists
            map_element "ol", to: :ordered_lists
            map_element "fmt-name", to: :fmt_name
            map_element "fmt-source", to: :fmt_source
            map_element "requirement", to: :requirement
            map_element "recommendation", to: :recommendation
            map_element "permission", to: :permission
            map_element "semx", to: :semx
            Metanorma::Document::Components::Inline::Vocabulary::
              VocabularyXmlMapping::INLINE_MAPPINGS
              .slice("em", "strong", "sub", "sup", "tt", "underline", "strike",
                     "smallcap", "span", "br", "tab", "stem", "fmt-stem")
              .each { |name, attribute| map_element name, to: attribute }
          end

          json do
            map "text", to: :json_text
          end

          def json_text
            if paragraphs && !paragraphs.empty?
              return paragraphs.map { |p| p.text || "" }.join(" ").strip
            end

            ct = content_text
            if ct.is_a?(Array) && !ct.empty?
              return ct.compact.join.strip
            end

            text&.filter_map do |t|
              t.is_a?(String) ? t : t.text
            end&.join
          end
        end
      end
    end
  end
end
