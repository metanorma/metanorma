# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        autoload :NameWithIdElement,
                 "metanorma/document/components/inline/name_with_id_element"
        autoload :StringElement,
                 "metanorma/document/components/inline/string_element"
        autoload :SmallCapElement,
                 "metanorma/document/components/inline/small_cap_element"
        autoload :CommaElement,
                 "metanorma/document/components/inline/comma_element"
        autoload :EnumCommaElement,
                 "metanorma/document/components/inline/enum_comma_element"
        autoload :KeywordElement,
                 "metanorma/document/components/inline/keyword_element"
        autoload :XrefElement,
                 "metanorma/document/components/inline/xref_element"
        autoload :ErefElement,
                 "metanorma/document/components/inline/eref_element"
        autoload :LinkElement,
                 "metanorma/document/components/inline/link_element"
        autoload :BrElement, "metanorma/document/components/inline/br_element"
        autoload :TabElement, "metanorma/document/components/inline/tab_element"
        autoload :ColumnbreakElement, "metanorma/document/components/inline/columnbreak_element"
        autoload :AsciimathElement,
                 "metanorma/document/components/inline/asciimath_element"
        autoload :MathElement,
                 "metanorma/document/components/inline/math_element"
        autoload :SupElement, "metanorma/document/components/inline/sup_element"
        autoload :SubElement, "metanorma/document/components/inline/sub_element"
        autoload :TtElement, "metanorma/document/components/inline/tt_element"
        autoload :StrongRawElement,
                 "metanorma/document/components/inline/strong_raw_element"
        autoload :EmRawElement,
                 "metanorma/document/components/inline/em_raw_element"
        autoload :StemInlineElement,
                 "metanorma/document/components/inline/stem_inline_element"
        autoload :ConceptElement,
                 "metanorma/document/components/inline/concept_element"
        autoload :FnElement, "metanorma/document/components/inline/fn_element"
        autoload :ReftermElement,
                 "metanorma/document/components/inline/refterm_element"
        autoload :ConceptReftermElement,
                 "metanorma/document/components/inline/concept_refterm_element"
        autoload :SemxChildElement,
                 "metanorma/document/components/inline/semx_child_element"
        autoload :SemxElement,
                 "metanorma/document/components/inline/semx_element"
        autoload :SpanElement,
                 "metanorma/document/components/inline/span_element"
        autoload :FmtStemElement,
                 "metanorma/document/components/inline/fmt_stem_element"
        autoload :FmtErefElement,
                 "metanorma/document/components/inline/fmt_eref_element"
        autoload :FmtOriginElement,
                 "metanorma/document/components/inline/fmt_origin_element"
        autoload :FmtSourceElement,
                 "metanorma/document/components/inline/fmt_source_element"
        autoload :FmtDateInlineElement,
                 "metanorma/document/components/inline/fmt_date_inline_element"
        autoload :SourcelocalityStackElement,
                 "metanorma/document/components/inline/sourcelocality_stack_element"
        autoload :FmtFnLabelElement,
                 "metanorma/document/components/inline/fmt_fn_label_element"
        autoload :FmtConceptElement,
                 "metanorma/document/components/inline/fmt_concept_element"
        autoload :FmtXrefElement,
                 "metanorma/document/components/inline/fmt_xref_element"
        autoload :FmtNameElement,
                 "metanorma/document/components/inline/fmt_name_element"
        autoload :FmtLadlLabelData,
                 "metanorma/document/components/inline/fmt_ladl_label_data"
        autoload :FmtTitleElement,
                 "metanorma/document/components/inline/fmt_title_element"
        autoload :FmtXrefLabelElement,
                 "metanorma/document/components/inline/fmt_xref_label_element"
        autoload :FmtFnBodyElement,
                 "metanorma/document/components/inline/fmt_fn_body_element"
        autoload :FmtPreferredElement,
                 "metanorma/document/components/inline/fmt_preferred_element"
        autoload :FmtDefinitionElement,
                 "metanorma/document/components/inline/fmt_definition_element"
        autoload :FmtTermsourceElement,
                 "metanorma/document/components/inline/fmt_termsource_element"
        autoload :FmtAdmittedElement,
                 "metanorma/document/components/inline/fmt_admitted_element"
        autoload :FmtIdentifierElement,
                 "metanorma/document/components/inline/fmt_identifier_element"
        autoload :IdentifierElement,
                 "metanorma/document/components/inline/identifier_element"
        autoload :BiblioTagElement,
                 "metanorma/document/components/inline/biblio_tag_element"
        autoload :LocalizedStringElement,
                 "metanorma/document/components/inline/localized_string_element"
        autoload :LocalizedStringsElement,
                 "metanorma/document/components/inline/localized_strings_element"
        autoload :FmtFootnoteContainerElement,
                 "metanorma/document/components/inline/fmt_footnote_container_element"
        autoload :FmtAnnotationBodyElement,
                 "metanorma/document/components/inline/fmt_annotation_body_element"
        autoload :FmtAnnotationEndElement,
                 "metanorma/document/components/inline/fmt_annotation_end_element"
        autoload :FmtAnnotationStartElement,
                 "metanorma/document/components/inline/fmt_annotation_start_element"
        autoload :VariantTitleElement,
                 "metanorma/document/components/inline/variant_title_element"
        autoload :FmtSourcecodeElement,
                 "metanorma/document/components/inline/fmt_sourcecode_element"
        autoload :AttributionElement,
                 "metanorma/document/components/inline/attribution_element"
        autoload :TitleWithAnnotationElement,
                 "metanorma/document/components/inline/title_with_annotation_element"
        autoload :DisplayTextElement,
                 "metanorma/document/components/inline/display_text_element"
        autoload :Bcp14Element,
                 "metanorma/document/components/inline/bcp14_element"
        autoload :Vocabulary,
                 "metanorma/document/components/inline/vocabulary"
        autoload :RenderedDisplay,
                 "metanorma/document/components/inline/rendered_display"
        autoload :SemanticContent,
                 "metanorma/document/components/inline/semantic_content"
        autoload :LocationElement,
                 "metanorma/document/components/inline/location_element"
        autoload :DateElement,
                 "metanorma/document/components/inline/date_element"
        autoload :FmtDateElement,
                 "metanorma/document/components/inline/fmt_date_element"
        autoload :ErefStack,
                 "metanorma/document/components/inline/eref_stack"
        autoload :ErrorMessage,
                 "metanorma/document/components/inline/error_message"
        autoload :TermrefElement,
                 "metanorma/document/components/inline/termref_element"
        autoload :SemanticMathElement,
                 "metanorma/document/components/inline/semantic_math_element"
        autoload :RenderedMathElement,
                 "metanorma/document/components/inline/rendered_math_element"
      end
    end
  end
end
