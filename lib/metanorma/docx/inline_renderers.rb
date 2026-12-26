# frozen_string_literal: true

module Metanorma
  module Docx
    # Per-element-type inline renderer classes. Each handler renders
    # one kind of model element (italic, link, footnote, etc.) into a
    # ParagraphBuilder. The InlineRenderers::Registry maps model
    # classes to handler instances and dispatches elements.
    #
    # Adding a new inline type = new handler class + one +register+
    # call in Registry#register_defaults — no edit to existing
    # dispatch logic (Open/Closed Principle).
    module InlineRenderers
      autoload :Base, "metanorma/docx/inline_renderers/base"
      autoload :Registry, "metanorma/docx/inline_renderers/registry"
      autoload :ItalicRenderer,
               "metanorma/docx/inline_renderers/italic_renderer"
      autoload :BoldRenderer, "metanorma/docx/inline_renderers/bold_renderer"
      autoload :SubscriptRenderer,
               "metanorma/docx/inline_renderers/subscript_renderer"
      autoload :SuperscriptRenderer,
               "metanorma/docx/inline_renderers/superscript_renderer"
      autoload :MonospaceRenderer,
               "metanorma/docx/inline_renderers/monospace_renderer"
      autoload :StrikethroughRenderer,
               "metanorma/docx/inline_renderers/strikethrough_renderer"
      autoload :UnderlineRenderer,
               "metanorma/docx/inline_renderers/underline_renderer"
      autoload :KeywordRenderer,
               "metanorma/docx/inline_renderers/keyword_renderer"
      autoload :SmallCapRenderer,
               "metanorma/docx/inline_renderers/smallcap_renderer"
      autoload :BreakRenderer, "metanorma/docx/inline_renderers/break_renderer"
      autoload :TabRenderer, "metanorma/docx/inline_renderers/tab_renderer"
      autoload :PageBreakRenderer,
               "metanorma/docx/inline_renderers/page_break_renderer"
      autoload :LinkRenderer, "metanorma/docx/inline_renderers/link_renderer"
      autoload :XrefRenderer, "metanorma/docx/inline_renderers/xref_renderer"
      autoload :ErefRenderer, "metanorma/docx/inline_renderers/eref_renderer"
      autoload :FmtXrefRenderer,
               "metanorma/docx/inline_renderers/fmt_xref_renderer"
      autoload :FootnoteRenderer,
               "metanorma/docx/inline_renderers/footnote_renderer"
      autoload :CalloutRenderer,
               "metanorma/docx/inline_renderers/callout_renderer"
      autoload :AnnotationStartRenderer,
               "metanorma/docx/inline_renderers/annotation_start_renderer"
      autoload :AnnotationEndRenderer,
               "metanorma/docx/inline_renderers/annotation_end_renderer"
      autoload :StemRenderer, "metanorma/docx/inline_renderers/stem_renderer"
      autoload :AsciimathRenderer,
               "metanorma/docx/inline_renderers/asciimath_renderer"
      autoload :ImageRenderer, "metanorma/docx/inline_renderers/image_renderer"
      autoload :BookmarkRenderer,
               "metanorma/docx/inline_renderers/bookmark_renderer"
      autoload :Bcp14Renderer, "metanorma/docx/inline_renderers/bcp14_renderer"
      autoload :SpanRenderer, "metanorma/docx/inline_renderers/span_renderer"
      autoload :SemxRenderer, "metanorma/docx/inline_renderers/semx_renderer"
      autoload :MixedInlineFallbackRenderer,
               "metanorma/docx/inline_renderers/mixed_inline_fallback_renderer"
      autoload :TermExpressionRenderer,
               "metanorma/docx/inline_renderers/term_expression_renderer"
      autoload :TermNameRenderer,
               "metanorma/docx/inline_renderers/term_name_renderer"
      autoload :NullRenderer, "metanorma/docx/inline_renderers/null_renderer"
    end
  end
end
