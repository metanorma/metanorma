# frozen_string_literal: true

require_relative "../../../document/plan_support"

module Metanorma
  module Standoc::Document
    module Metadata
      # <presentation-metadata> carries rendering hints for the document.
      #
      # Current serialization uses typed children (toc-heading-levels,
      # document-scheme, the OGC color-* family, OIML doctype-alias/fonts,
      # isodoc html-details-open, the taste theme fields). The legacy
      # serialization (still emitted into misc-container by some flavors)
      # uses <name>/<value> pairs instead. Both shapes are mapped here so
      # either round-trips losslessly. map_element order matches the order
      # emitted by metanorma across spec fixtures.
      class PresentationMetadata < Lutaml::Model::Serializable
        attribute :color_secondary, :string
        attribute :backcover_text, :string
        attribute :doctype_alias, :string
        attribute :stage_alias, :string
        attribute :middle_title, :string
        attribute :annex_delim, :string
        attribute :document_scheme, :string
        attribute :index_case_sensitive, :string
        attribute :color_admonition_caution, :string
        attribute :color_admonition_editor, :string
        attribute :color_admonition_important, :string
        attribute :color_admonition_note, :string
        attribute :color_admonition_safety_precaution, :string
        attribute :color_admonition_tip, :string
        attribute :color_admonition_todo, :string
        attribute :color_admonition_warning, :string
        attribute :color_background_definition_description, :string
        attribute :color_background_definition_term, :string
        attribute :color_background_page, :string
        attribute :color_background_table_header, :string
        attribute :color_background_table_row_even, :string
        attribute :color_background_table_row_odd, :string
        attribute :color_background_term_admitted_label, :string
        attribute :color_background_term_deprecated_label, :string
        attribute :color_background_term_preferred_label, :string
        attribute :color_background_text_label_legacy, :string
        attribute :color_secondary_shade1, :string
        attribute :color_secondary_shade2, :string
        attribute :color_secondary_shade3, :string
        attribute :color_secondary_shade4, :string
        attribute :color_list_label, :string
        attribute :color_cover_title, :string
        attribute :color_cover_background, :string
        attribute :color_clause_union_background, :string
        attribute :color_backpage_background, :string
        attribute :color_text, :string
        attribute :color_text_title, :string
        attribute :toc_heading_levels, :string
        attribute :html_toc_heading_levels, :string
        attribute :doc_toc_heading_levels, :string
        attribute :pdf_toc_heading_levels, :string
        attribute :html_details_open, :string
        attribute :output_extensions, :string
        attribute :fonts, :string, collection: true
        attribute :ol_label_list, :string, collection: true
        attribute :ul_label_list, :string, collection: true
        attribute :ol_label_template_alphabet, :string
        attribute :ol_label_template_alphabet_upper, :string
        attribute :ol_label_template_roman, :string
        attribute :ol_label_template_roman_upper, :string
        attribute :ol_label_template_arabic, :string
        attribute :layout_columns, :string
        attribute :wmo_cover_class, :string
        attribute :coverpage_image, CoverpageImage
        attribute :innercoverpage_image, CoverpageImage
        attribute :tocside_image, CoverpageImage
        attribute :backpage_image, CoverpageImage
        attribute :cover_subtitle, :string
        attribute :adopted_comment, :string, collection: true
        attribute :custom_charset_font, :string, collection: true
        attribute :cie_preface_roman_case, :string
        attribute :render_document_annotations, :string
        # GB cover-page strings the GB presentation metadata pass emits
        # into presentation-metadata (metanorma-gb presentation/metadata).
        # Applied only where the plan hydrator keeps declared-model
        # children interpretive (#2170); see PlanSupport.
        plan_safe = Metanorma::Document::PlanSupport.declared_model_hydration?
        if plan_safe
          attribute :gb_standard_class, :string
          attribute :gb_issuer, :string
          attribute :gb_supersedes_label, :string
        end
        attribute :pdf_debug, :string
        attribute :name, :string
        attribute :value, :string
        attribute :gb_standard_class, :string
        attribute :gb_issuer, :string
        attribute :gb_supersedes_label, :string

        xml do
          element "presentation-metadata"
          map_element "color-secondary", to: :color_secondary
          map_element "backcover-text", to: :backcover_text
          map_element "doctype-alias", to: :doctype_alias
          map_element "stage-alias", to: :stage_alias
          map_element "middle-title", to: :middle_title
          map_element "annex-delim", to: :annex_delim
          map_element "render-document-annotations",
                      to: :render_document_annotations
          map_element "document-scheme", to: :document_scheme
          map_element "index-case-sensitive", to: :index_case_sensitive
          map_element "custom-charset-font", to: :custom_charset_font
          map_element "pdf-debug", to: :pdf_debug
          map_element "output-extensions", to: :output_extensions
          map_element "coverpage-image", to: :coverpage_image
          map_element "innercoverpage-image", to: :innercoverpage_image
          map_element "tocside-image", to: :tocside_image
          map_element "backpage-image", to: :backpage_image
          map_element "color-admonition-caution",
                      to: :color_admonition_caution
          map_element "color-admonition-editor",
                      to: :color_admonition_editor
          map_element "color-admonition-important",
                      to: :color_admonition_important
          map_element "color-admonition-note",
                      to: :color_admonition_note
          map_element "color-admonition-safety-precaution",
                      to: :color_admonition_safety_precaution
          map_element "color-admonition-tip",
                      to: :color_admonition_tip
          map_element "color-admonition-todo",
                      to: :color_admonition_todo
          map_element "color-admonition-warning",
                      to: :color_admonition_warning
          map_element "color-background-definition-description",
                      to: :color_background_definition_description
          map_element "color-background-definition-term",
                      to: :color_background_definition_term
          map_element "color-background-page",
                      to: :color_background_page
          map_element "color-background-table-header",
                      to: :color_background_table_header
          map_element "color-background-table-row-even",
                      to: :color_background_table_row_even
          map_element "color-background-table-row-odd",
                      to: :color_background_table_row_odd
          map_element "color-background-term-admitted-label",
                      to: :color_background_term_admitted_label
          map_element "color-background-term-deprecated-label",
                      to: :color_background_term_deprecated_label
          map_element "color-background-term-preferred-label",
                      to: :color_background_term_preferred_label
          map_element "color-background-text-label-legacy",
                      to: :color_background_text_label_legacy
          map_element "color-secondary-shade-1",
                      to: :color_secondary_shade1
          map_element "color-secondary-shade-2",
                      to: :color_secondary_shade2
          map_element "color-secondary-shade-3",
                      to: :color_secondary_shade3
          map_element "color-secondary-shade-4",
                      to: :color_secondary_shade4
          map_element "color-list-label", to: :color_list_label
          map_element "color-cover-title", to: :color_cover_title
          map_element "color-cover-background", to: :color_cover_background
          map_element "color-clause-union-background",
                      to: :color_clause_union_background
          map_element "color-backpage-background",
                      to: :color_backpage_background
          map_element "color-text", to: :color_text
          map_element "color-text-title", to: :color_text_title
          map_element "toc-heading-levels", to: :toc_heading_levels
          map_element "html-toc-heading-levels", to: :html_toc_heading_levels
          map_element "doc-toc-heading-levels", to: :doc_toc_heading_levels
          map_element "pdf-toc-heading-levels", to: :pdf_toc_heading_levels
          map_element "html-details-open", to: :html_details_open
          map_element "fonts", to: :fonts
          map_element "ol-label-list", to: :ol_label_list
          map_element "ul-label-list", to: :ul_label_list
          map_element "ol-label-template-alphabet",
                      to: :ol_label_template_alphabet
          map_element "ol-label-template-alphabet_upper",
                      to: :ol_label_template_alphabet_upper
          map_element "ol-label-template-roman",
                      to: :ol_label_template_roman
          map_element "ol-label-template-roman_upper",
                      to: :ol_label_template_roman_upper
          map_element "ol-label-template-arabic",
                      to: :ol_label_template_arabic
          map_element "layout-columns", to: :layout_columns
          map_element "wmo-cover-class", to: :wmo_cover_class
          map_element "cover-subtitle", to: :cover_subtitle
          map_element "adopted-comment", to: :adopted_comment
          map_element "cie-preface-roman-case",
                      to: :cie_preface_roman_case
          if plan_safe
            map_element "gb-standard-class", to: :gb_standard_class
            map_element "gb-issuer", to: :gb_issuer
            map_element "gb-supersedes-label", to: :gb_supersedes_label
          end
          map_element "name", to: :name
          map_element "value", to: :value
          map_element "gb-standard-class", to: :gb_standard_class
          map_element "gb-issuer", to: :gb_issuer
          map_element "gb-supersedes-label", to: :gb_supersedes_label
        end
      end
    end
  end
end
