# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Tables
        # Shared XML mapping for TableCell and its <td>/<th> subclasses.
        # lutaml-model does not inherit xml mappings into a subclass's
        # `xml do` block — a bare redeclaration silently drops every
        # parent map_element (the #51 root cause: stems inside cells
        # parsed hollow). Each subclass applies this module after
        # declaring its element name.
        module TableCellXmlMapping
          module_function

          # Elements a cell admits beside the shared inline vocabulary.
          CELL_ELEMENTS = {
            "ruby" => :ruby,
            "p" => :p,
            "dl" => :dl,
            "ul" => :ul,
            "ol" => :ol,
            "figure" => :figure,
            "pre" => :literal_blocks,
            "formula" => :formula,
            "note" => :note,
            "admonition" => :admonition,
            "example" => :example,
            "quote" => :quote,
            "sourcecode" => :sourcecode,
            "source" => :source,
            "table" => :table,
            "key" => :key,
            "fmt-name" => :fmt_name,
            "identifier" => :identifier,
            "fmt-identifier" => :fmt_identifier,
            "requirement" => :requirement,
            "recommendation" => :recommendation,
            "permission" => :permission,
            "passthrough" => :passthrough,
          }.freeze

          def apply(mapping)
            mapping.map_attribute "id", to: :id
            mapping.map_attribute "anchor", to: :anchor
            mapping.map_attribute "colspan", to: :colspan
            mapping.map_attribute "rowspan", to: :rowspan
            mapping.map_attribute "align", to: :align
            mapping.map_attribute "valign", to: :valign
            mapping.map_attribute "style", to: :style
            mapping.map_attribute "semx-id", to: :semx_id
            mapping.map_content to: :text
            Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping
              .apply_inline_mappings(mapping)
            CELL_ELEMENTS.each do |name, attr|
              mapping.map_element name, to: attr
            end
          end
        end

        # Base class for table cells with common attributes and mixed content.
        class TableCell < Lutaml::Model::Serializable
          attribute :id, :string
          attribute :anchor, :string
          attribute :colspan, :integer
          attribute :rowspan, :integer
          attribute :align, :string
          attribute :valign, :string
          attribute :style, :string
          include Metanorma::Document::Components::Inline::Vocabulary

          attribute :ruby, Metanorma::Document::Components::TextElements::RubyElement,
                    collection: true
          attribute :p, "Metanorma::Document::Components::Paragraphs::ParagraphBlock",
                    collection: true
          attribute :dl, "Metanorma::Document::Components::Lists::DefinitionList",
                    collection: true
          attribute :ul, "Metanorma::Document::Components::Lists::UnorderedList",
                    collection: true
          attribute :ol, "Metanorma::Document::Components::Lists::OrderedList",
                    collection: true
          attribute :figure, "Metanorma::Document::Components::AncillaryBlocks::FigureBlock",
                    collection: true
          # A literal block inside a table cell is a bare <pre> (the legacy
          # front end's table-cell literal, metanorma#1616).
          attribute :literal_blocks,
                    "Metanorma::Document::Components::AncillaryBlocks::LiteralBlock",
                    collection: true
          attribute :formula, "Metanorma::Document::Components::AncillaryBlocks::FormulaBlock",
                    collection: true
          attribute :note, "Metanorma::Document::Components::Blocks::NoteBlock",
                    collection: true
          # A TIP/CAUTION/IMPORTANT/WARNING admonition inside a cell.
          attribute :admonition,
                    "Metanorma::Document::Components::MultiParagraph::AdmonitionBlock",
                    collection: true
          attribute :example, "Metanorma::Document::Components::AncillaryBlocks::ExampleBlock",
                    collection: true
          attribute :quote, "Metanorma::Document::Components::MultiParagraph::QuoteBlock",
                    collection: true
          attribute :sourcecode, "Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock",
                    collection: true
          attribute :source,
                    Metanorma::Document::Components::ReferenceElements::SourceElement,
                    collection: true

          # Nested provision models (requirement trees inside cells).
          attribute :requirement, "Metanorma::Document::Components::Blocks::RequirementModel",
                    collection: true
          attribute :recommendation,
                    "Metanorma::Document::Components::Blocks::RecommendationModel",
                    collection: true
          attribute :permission,
                    "Metanorma::Document::Components::Blocks::PermissionModel",
                    collection: true

          # Nested tables (table inside td/th). String-typed: breaks the
          # TableCell ⇄ TableBlock autoload cycle (cell → nested table →
          # rows → cells).
          attribute :table,
                    "Metanorma::Document::Components::Tables::TableBlock",
                    collection: true

          # Key definitions inside table cells
          attribute :key, "Metanorma::Document::Components::AncillaryBlocks::KeyElement"
          attribute :passthrough,
                    "Metanorma::Document::Components::Blocks::Passthrough",
                    collection: true

          # Presentation-specific elements
          attribute :semx_id, :string
          # Column headers of list tables carry their title in fmt-name.
          attribute :fmt_name,
                    Metanorma::Document::Components::Inline::FmtNameElement
          # Footnote bodies some flavors (JIS) place in a tfoot cell.
          attribute :fmt_footnote_container,
                    Metanorma::Document::Components::Inline::FmtFootnoteContainerElement,
                    collection: true
          attribute :identifier,
                    Metanorma::Document::Components::Inline::IdentifierElement, collection: true
          attribute :fmt_identifier,
                    Metanorma::Document::Components::Inline::FmtIdentifierElement, collection: true

          xml do
            mixed_content
            TableCellXmlMapping.apply(self)
            map_element "fmt-footnote-container", to: :fmt_footnote_container
          end
        end
      end
    end
  end
end
