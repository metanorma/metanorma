# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        # <semx> wraps a rendered-display slice of an inline element.
        #
        # History: BUGS.sts 06 reported that direct text content of
        # <semx> was captured by the parent's text attribute rather
        # than SemxElement#text when parsed nested. Verified
        # non-reproducible at lutaml-model commit 38f90b7a (which
        # added regression coverage for nested mixed_content text
        # ownership in PR lutaml/lutaml-model#732). Likely resolved
        # upstream between metanorma-document 0.2.9 and current HEAD.
        class SemxElement < Lutaml::Model::Serializable
          attribute :element_attr, :string
          attribute :source, :string
          attribute :text, :string, collection: true
          attribute :fmt_xref, "Metanorma::Document::Components::Inline::FmtXrefElement",
                    collection: true
          attribute :fmt_eref,
                    "Metanorma::Document::Components::Inline::FmtErefElement",
                    collection: true
          attribute :fmt_origin,
                    "Metanorma::Document::Components::Inline::FmtOriginElement",
                    collection: true
          attribute :fmt_concept, "Metanorma::Document::Components::Inline::FmtConceptElement",
                    collection: true
          attribute :asciimath, AsciimathElement, collection: true
          attribute :math, RenderedMathElement, collection: true
          attribute :p, "Metanorma::Document::Components::Paragraphs::ParagraphBlock",
                    collection: true
          attribute :semx, "Metanorma::Document::Components::Inline::SemxElement",
                    collection: true
          attribute :strong, StrongRawElement, collection: true
          attribute :origin, ErefElement, collection: true
          attribute :em, EmRawElement, collection: true
          attribute :ruby, "Metanorma::Document::Components::TextElements::RubyElement", collection: true
          attribute :fmt_link, LinkElement, collection: true
          attribute :sup, SupElement, collection: true
          attribute :strike, TextElements::StrikeElement, collection: true
          # Change marks inside a presented slice (e.g. an amended title).
          attribute :add, "Metanorma::Document::Elements::Add", collection: true
          attribute :del, "Metanorma::Document::Elements::Del", collection: true
          attribute :underline, TextElements::UnderlineElement,
                    collection: true
          attribute :smallcap, SmallCapElement, collection: true
          attribute :string_child, StringElement, collection: true
          attribute :span, "Metanorma::Document::Components::Inline::SpanElement",
                    collection: true
          attribute :xref, XrefElement, collection: true
          attribute :callout,
                    Metanorma::Document::Components::ReferenceElements::Callout,
                    collection: true
          attribute :eref, ErefElement, collection: true
          attribute :refterm, ReftermElement, collection: true
          # A presented slice carries the point anchors of the element it
          # restates (section titles hold their own bookmarks); without
          # this mapping they drop at parse and every xref into the
          # section dangles.
          attribute :bookmark, Metanorma::Document::Components::IdElements::Bookmark,
                    collection: true
          attribute :ol, "Metanorma::Document::Components::Lists::OrderedList",
                    collection: true
          attribute :ul, "Metanorma::Document::Components::Lists::UnorderedList",
                    collection: true
          attribute :fmt_preferred,
                    "Metanorma::Document::Components::Inline::FmtPreferredElement",
                    collection: true
          # The source attribution a table cell's description carries
          # beside its paragraphs.
          attribute :fmt_source,
                    "Metanorma::Document::Components::Inline::FmtSourceElement",
                    collection: true
          # The presented math of a name (isodoc's fmt_caption2 wraps an
          # example name's stem in a semx inside fmt-name).
          attribute :fmt_stem,
                    "Metanorma::Document::Components::Inline::FmtStemElement",
                    collection: true

          # Term/metadata child elements
          attribute :title_child, SemxChildElement, collection: true
          attribute :name_child, SemxChildElement, collection: true
          attribute :preferred_child, SemxChildElement, collection: true
          attribute :admitted_child, SemxChildElement, collection: true
          attribute :deprecates_child, SemxChildElement, collection: true
          attribute :domain_child, SemxChildElement, collection: true
          attribute :definition_child, SemxChildElement, collection: true
          attribute :verbal_definition_child, SemxChildElement, collection: true
          attribute :identifier_child, SemxChildElement, collection: true
          attribute :source_child, SemxChildElement, collection: true
          attribute :author_child, SemxChildElement, collection: true
          attribute :callout_annotation_child, SemxChildElement,
                    collection: true
          attribute :modification_child, SemxChildElement, collection: true
          attribute :annotation_child, SemxChildElement, collection: true

          # Existing model classes reused inside semx
          attribute :stem_child, StemInlineElement, collection: true
          attribute :concept_child, ConceptElement, collection: true
          attribute :fn_child, FnElement, collection: true
          attribute :link_child, LinkElement, collection: true
          attribute :sub_child, SubElement, collection: true
          attribute :tt_child, TtElement, collection: true
          attribute :br_child, BrElement, collection: true
          attribute :tab_child, TabElement, collection: true

          # Block elements inside semx
          attribute :table, "Metanorma::Document::Components::Tables::TableBlock",
                    collection: true
          attribute :figure_child, "Metanorma::Document::Components::AncillaryBlocks::FigureBlock",
                    collection: true
          attribute :formula_child, "Metanorma::Document::Components::AncillaryBlocks::FormulaBlock",
                    collection: true
          attribute :sourcecode_child, "Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock",
                    collection: true
          attribute :example_child,
                    "Metanorma::Document::Components::AncillaryBlocks::ExampleBlock",
                    collection: true
          attribute :note_child,
                    "Metanorma::Document::Components::Blocks::NoteBlock",
                    collection: true

          xml do
            element "semx"
            mixed_content
            map_attribute "element", to: :element_attr
            map_attribute "source", to: :source
            map_content to: :text
            map_element "fmt-xref", to: :fmt_xref
            map_element "callout", to: :callout
            map_element "fmt-eref", to: :fmt_eref
            map_element "fmt-origin", to: :fmt_origin
            map_element "fmt-concept", to: :fmt_concept
            map_element "asciimath", to: :asciimath
            map_element "math", to: :math
            map_element "p", to: :p
            map_element "semx", to: :semx
            map_element "strong", to: :strong
            map_element "origin", to: :origin
            map_element "em", to: :em
            map_element "ruby", to: :ruby
            map_element "fmt-link", to: :fmt_link
            map_element "sup", to: :sup
            map_element "strike", to: :strike
            map_element "underline", to: :underline
            map_element "add", to: :add
            map_element "del", to: :del
            map_element "smallcap", to: :smallcap
            map_element "string", to: :string_child
            map_element "span", to: :span
            map_element "xref", to: :xref
            map_element "bookmark", to: :bookmark
            map_element "eref", to: :eref
            map_element "refterm", to: :refterm
            map_element "ol", to: :ol
            map_element "ul", to: :ul
            map_element "fmt-preferred", to: :fmt_preferred
            map_element "fmt-source", to: :fmt_source
            map_element "fmt-stem", to: :fmt_stem
            # Term/metadata children
            map_element "title", to: :title_child
            map_element "name", to: :name_child
            map_element "preferred", to: :preferred_child
            map_element "admitted", to: :admitted_child
            map_element "deprecates", to: :deprecates_child
            map_element "domain", to: :domain_child
            map_element "definition", to: :definition_child
            map_element "verbal-definition", to: :verbal_definition_child
            map_element "identifier", to: :identifier_child
            map_element "source", to: :source_child
            map_element "author", to: :author_child
            map_element "callout-annotation", to: :callout_annotation_child
            map_element "modification", to: :modification_child
            map_element "annotation", to: :annotation_child
            # Reused model classes
            map_element "stem", to: :stem_child
            map_element "concept", to: :concept_child
            map_element "fn", to: :fn_child
            map_element "link", to: :link_child
            map_element "sub", to: :sub_child
            map_element "tt", to: :tt_child
            map_element "br", to: :br_child
            map_element "tab", to: :tab_child
            # Block children
            map_element "table", to: :table
            map_element "figure", to: :figure_child
            map_element "formula", to: :formula_child
            map_element "sourcecode", to: :sourcecode_child
            map_element "example", to: :example_child
            map_element "note", to: :note_child
          end
        end
      end
    end
  end
end
