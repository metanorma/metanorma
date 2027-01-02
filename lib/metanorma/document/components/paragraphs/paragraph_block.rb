# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Paragraphs
        # Default block of textual content.
        class ParagraphBlock < Metanorma::Document::Components::Blocks::BasicBlock
          attribute :id, :string
          attribute :anchor, :string
          attribute :deviation, :string
          attribute :alignment, :string
          attribute :semx_id, :string
          attribute :original_id, :string
          attribute :keep_with_next, :boolean
          attribute :keep_with_previous, :boolean
          attribute :indent, :string
          attribute :class_attr, :string
          attribute :type_attr, :string
          attribute :depth, :integer
          attribute :displayorder, :integer
          attribute :text, :string, collection: true

          # Inline elements
          attribute :em, Metanorma::Document::Components::Inline::EmRawElement,
                    collection: true
          attribute :ruby, Metanorma::Document::Components::TextElements::RubyElement,
                    collection: true
          attribute :strong, Metanorma::Document::Components::Inline::StrongRawElement,
                    collection: true
          attribute :smallcap, Metanorma::Document::Components::Inline::SmallCapElement,
                    collection: true
          attribute :sub, Metanorma::Document::Components::Inline::SubElement,
                    collection: true
          attribute :sup, Metanorma::Document::Components::Inline::SupElement,
                    collection: true
          attribute :tt, Metanorma::Document::Components::Inline::TtElement,
                    collection: true
          attribute :underline, Metanorma::Document::Components::TextElements::UnderlineElement,
                    collection: true
          attribute :strike, Metanorma::Document::Components::TextElements::StrikeElement,
                    collection: true
          attribute :keyword,
                    Metanorma::Document::Components::Inline::KeywordElement,
                    collection: true
          attribute :fmt_annotation_end,
                    Metanorma::Document::Components::Inline::FmtAnnotationEndElement, collection: true
          attribute :fmt_annotation_start,
                    Metanorma::Document::Components::Inline::FmtAnnotationStartElement, collection: true
          attribute :br, Metanorma::Document::Components::Inline::BrElement,
                    collection: true
          attribute :xref, Metanorma::Document::Components::Inline::XrefElement,
                    collection: true
          attribute :eref, Metanorma::Document::Components::Inline::ErefElement,
                    collection: true
          attribute :link, Metanorma::Document::Components::Inline::LinkElement,
                    collection: true
          attribute :span, Metanorma::Document::Components::Inline::SpanElement,
                    collection: true
          attribute :stem, "Metanorma::Document::Components::Inline::StemInlineElement",
                    collection: true
          attribute :concept, Metanorma::Document::Components::Inline::ConceptElement,
                    collection: true
          attribute :fn, Metanorma::Document::Components::Inline::FnElement,
                    collection: true
          # BlockSource: the standoc schema interleaves source citations
          # into paragraphs (the plateau flavor attaches them to the
          # preceding paragraph).
          attribute :sources,
                    Metanorma::Document::Components::ReferenceElements::SourceElement,
                    collection: true
          attribute :note, Metanorma::Document::Components::Blocks::NoteBlock,
                    collection: true
          # MN nests trailing examples inside the last <p>; string-typed
          # to avoid the eager ParagraphBlock⇄ExampleBlock load cycle.
          attribute :example,
                    "Metanorma::Document::Components::AncillaryBlocks::ExampleBlock",
                    collection: true
          # Presentation XML can place a definition list or a key inside a
          # paragraph (JIS inline key lists); string-typed like example.
          attribute :dl, "Metanorma::Document::Components::Lists::DefinitionList",
                    collection: true
          attribute :key, "Metanorma::Document::Components::AncillaryBlocks::KeyElement",
                    collection: true
          attribute :semx, "Metanorma::Document::Components::Inline::SemxElement",
                    collection: true
          attribute :tab, Metanorma::Document::Components::Inline::TabElement,
                    collection: true
          attribute :fmt_stem, "Metanorma::Document::Components::Inline::FmtStemElement",
                    collection: true
          attribute :fmt_fn_label,
                    Metanorma::Document::Components::Inline::FmtFnLabelElement, collection: true
          attribute :fmt_concept,
                    Metanorma::Document::Components::Inline::FmtConceptElement, collection: true
          attribute :bookmark, Metanorma::Document::Components::IdElements::Bookmark,
                    collection: true
          attribute :bcp14, Metanorma::Document::Components::Inline::Bcp14Element,
                    collection: true
          attribute :index, Metanorma::Document::Components::EmptyElements::IndexElement,
                    collection: true
          attribute :index_xref,
                    "Metanorma::Document::Components::ReferenceElements::IndexXrefElement",
                    collection: true
          attribute :image, Metanorma::Document::Components::IdElements::Image,
                    collection: true
          attribute :add, "Metanorma::Document::Elements::Add",
                    collection: true
          attribute :del, "Metanorma::Document::Elements::Del",
                    collection: true
          attribute :select, "Metanorma::Document::Elements::Select", collection: true
          attribute :textarea, "Metanorma::Document::Elements::Textarea", collection: true
          attribute :label, "Metanorma::Document::Elements::Label", collection: true
          attribute :input, Metanorma::Document::Elements::Input,
                    collection: true
          attribute :passthrough, Metanorma::Document::Components::Blocks::Passthrough,
                    collection: true
          attribute :date, Metanorma::Document::Components::Inline::DateElement,
                    collection: true
          attribute :fmt_date, Metanorma::Document::Components::Inline::FmtDateElement,
                    collection: true
          attribute :identifier, Metanorma::Document::Components::Inline::IdentifierElement,
                    collection: true
          attribute :fmt_identifier,
                    Metanorma::Document::Components::Inline::FmtIdentifierElement, collection: true
          # A requirement table's header cell holds its caption in a paragraph.
          attribute :fmt_name, "Metanorma::Document::Components::Inline::FmtNameElement"
          attribute :erefstack, Metanorma::Document::Components::Inline::ErefStack,
                    collection: true

          # JSON serialization attributes
          attribute :json_type, :string
          attribute :json_content, :string

          json do
            map "type", to: :json_type
            map "id", to: :id
            map "content", to: :json_content
          end

          attribute :coverpage, :boolean

          xml do
            map_attribute "coverpage", to: :coverpage
            element "p"
            mixed_content
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "deviation", to: :deviation
            map_attribute "align", to: :alignment
            map_attribute "semx-id", to: :semx_id
            map_attribute "original-id", to: :original_id
            map_attribute "keep-with-next", to: :keep_with_next
            map_attribute "keep-with-previous", to: :keep_with_previous
            map_attribute "indent", to: :indent
            map_attribute "class", to: :class_attr
            map_attribute "type", to: :type_attr
            map_attribute "depth", to: :depth
            map_attribute "displayorder", to: :displayorder
            map_content to: :text
            map_element "em", to: :em
            map_element "ruby", to: :ruby
            map_element "strong", to: :strong
            map_element "smallcap", to: :smallcap
            map_element "sub", to: :sub
            map_element "sup", to: :sup
            map_element "tt", to: :tt
            map_element "underline", to: :underline
            map_element "strike", to: :strike
            map_element "keyword", to: :keyword
            map_element "br", to: :br
            map_element "xref", to: :xref
            map_element "eref", to: :eref
            map_element "link", to: :link
            map_element "span", to: :span
            map_element "stem", to: :stem
            map_element "concept", to: :concept
            map_element "fn", to: :fn
            map_element "source", to: :sources
            map_element "note", to: :note
            map_element "dl", to: :dl
            map_element "key", to: :key
            map_element "example", to: :example
            map_element "fmt-annotation-end", to: :fmt_annotation_end
            map_element "fmt-annotation-start", to: :fmt_annotation_start
            map_element "semx", to: :semx
            map_element "tab", to: :tab
            map_element "fmt-stem", to: :fmt_stem
            map_element "fmt-fn-label", to: :fmt_fn_label
            map_element "fmt-concept", to: :fmt_concept
            map_element "bookmark", to: :bookmark
            map_element "bcp14", to: :bcp14
            map_element "index", to: :index
            map_element "index-xref", to: :index_xref
            map_element "image", to: :image
            map_element "add", to: :add
            map_element "del", to: :del
            map_element "input", to: :input
            map_element "select", to: :select
            map_element "textarea", to: :textarea
            map_element "label", to: :label
            map_element "passthrough", to: :passthrough
            map_element "date", to: :date
            map_element "fmt-date", to: :fmt_date
            map_element "identifier", to: :identifier
            map_element "fmt-identifier", to: :fmt_identifier
            map_element "erefstack", to: :erefstack
            map_element "fmt-name", to: :fmt_name
          end

          def json_content
            t = text
            if t
              joined = t.is_a?(Array) ? t.join : t
              return joined unless joined.strip.empty?
            end
            ""
          end

          def json_type
            "paragraph"
          end
        end
      end
    end
  end
end
