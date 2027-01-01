# frozen_string_literal: true

module Metanorma
  module Docx
    # Per-content-type renderer classes. Each renderer handles one kind
    # of model node (Note, Figure, Table, etc.); the Renderers::Registry
    # maps model classes to renderer instances and dispatches nodes.
    module Renderers
      autoload :Base,                  "metanorma/docx/renderers/base"
      autoload :Walker,                "metanorma/docx/renderers/walker"
      autoload :Registry,              "metanorma/docx/renderers/registry"
      autoload :NoteContent, "metanorma/docx/renderers/note_content"
      autoload :ProvisionRenderer,
               "metanorma/docx/renderers/provision_renderer"
      autoload :NoteRenderer, "metanorma/docx/renderers/note_renderer"
      autoload :ExampleRenderer,
               "metanorma/docx/renderers/example_renderer"
      autoload :AdmonitionRenderer,
               "metanorma/docx/renderers/admonition_renderer"
      autoload :QuoteRenderer, "metanorma/docx/renderers/quote_renderer"
      autoload :DefinitionListRenderer,
               "metanorma/docx/renderers/definition_list_renderer"
      autoload :DefinitionSectionRenderer,
               "metanorma/docx/renderers/definition_section_renderer"
      autoload :FigureRenderer, "metanorma/docx/renderers/figure_renderer"
      autoload :ParagraphRenderer,
               "metanorma/docx/renderers/paragraph_renderer"
      autoload :OrderedListRenderer,
               "metanorma/docx/renderers/ordered_list_renderer"
      autoload :UnorderedListRenderer,
               "metanorma/docx/renderers/unordered_list_renderer"
      autoload :TableRenderer, "metanorma/docx/renderers/table_renderer"
      autoload :TableRowSpans, "metanorma/docx/renderers/table_row_spans"
      autoload :TableColumnWidths,
               "metanorma/docx/renderers/table_column_widths"
      autoload :TableFootnotes, "metanorma/docx/renderers/table_footnotes"
      autoload :TableAttachmentBuffer,
               "metanorma/docx/renderers/table_attachment_buffer"
      autoload :ListItemContent, "metanorma/docx/renderers/list_item_content"
      autoload :ListAttachments, "metanorma/docx/renderers/list_attachments"
      autoload :BulletlessList, "metanorma/docx/renderers/bulletless_list"
      autoload :TableCellElement, "metanorma/docx/renderers/table_cell_element"
      autoload :ImageRenderer, "metanorma/docx/renderers/image_renderer"
      autoload :SectionRenderer,
               "metanorma/docx/renderers/section_renderer"
      autoload :ClauseRenderer,       "metanorma/docx/renderers/clause_renderer"
      autoload :AnnexRenderer,        "metanorma/docx/renderers/annex_renderer"
      autoload :TermsSectionRenderer,
               "metanorma/docx/renderers/terms_section_renderer"
      autoload :TermRenderer, "metanorma/docx/renderers/term_renderer"
      autoload :BibliographyRenderer,
               "metanorma/docx/renderers/bibliography_renderer"
      autoload :ReferencesRenderer,
               "metanorma/docx/renderers/references_renderer"
      autoload :AmendRenderer, "metanorma/docx/renderers/amend_renderer"
      autoload :PageBreakRenderer,
               "metanorma/docx/renderers/page_break_renderer"
      autoload :HorizontalRuleRenderer,
               "metanorma/docx/renderers/horizontal_rule_renderer"
      autoload :NullRenderer, "metanorma/docx/renderers/null_renderer"
    end
  end
end
