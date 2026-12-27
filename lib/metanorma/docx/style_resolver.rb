# frozen_string_literal: true

module Metanorma
  module Docx
    # Single entry point for all DOCX style resolution.
    #
    # Wraps a DocxStyleMapping, a StyleLibrary (definitions), and a
    # Context to provide:
    #
    #   - paragraph_style!(key)        — strict, raises UnknownStyleError
    #   - paragraph_style_or_nil(key)  — lenient, returns nil on miss
    #   - context-aware dispatch       — based on Context#zone (enum)
    #
    # Strict variant is used when the caller requires the style to
    # exist (a missing mapping is a configuration bug).
    #
    # Context-aware dispatch rules:
    #   - :annex       → annex heading + annex figure/table titles
    #   - :foreword    → ForewordText body style
    #   - :note        → Note body style (Noteindent when nested in an example)
    #   - :example     → Exampleindent body style
    #   - :formula     → Formuladescription body style (e.g. "where:" text)
    #   - :bibliography → BiblioText body style
    #   - :normative   → normref body style
    #   - :body, :annex, :introduction → BodyText (the DOC chain's
    #     body paragraph style; a paragraph with no class)
    #   - :table, :figure, :definitions → default (nil)
    class StyleResolver
      attr_reader :mapping, :library, :context

      def initialize(style_mapping, context, library: nil)
        @mapping = style_mapping
        @context = context
        @library = library
      end

      # Strict paragraph-style lookup. Raises UnknownStyleError on miss.
      def paragraph_style!(key, role: key)
        value = @mapping.paragraph_style(key)
        return value if value

        raise UnknownStyleError.new(key, role: role, context: @context)
      end

      # Lenient lookup. Returns nil on miss.
      def paragraph_style_or_nil(key)
        @mapping.paragraph_style(key)
      end

      # Backward-compatible alias: returns nil on miss.
      def paragraph_style(key)
        @mapping.paragraph_style(key)
      end

      # Extra paragraph spacing (twips) for +key+, or nil when unset.
      def spacing_for(key)
        @mapping.spacing_for(key)
      end

      # Strict character-style lookup.
      def character_style!(key, role: key)
        value = @mapping.character_style(key)
        return value if value

        raise UnknownStyleError.new(key, role: role, context: @context)
      end

      def character_style_or_nil(key)
        @mapping.character_style(key)
      end

      def character_style(key)
        @mapping.character_style(key)
      end

      def class_style(class_attr)
        key = normalize_class_key(class_attr)
        @mapping.paragraph_style(key)
      end

      # Context-aware body text style. Returns nil in zones without a body style
      # (table, figure, definitions).
      # Single dispatch via Context#zone — no boolean chain.
      #
      # For zones that publish a "continued" variant (note, example),
      # the 2nd+ paragraphs pick up the continued style key instead of
      # the initial one. The counter is bumped by ParagraphRenderer
      # after each render via Context#mark_zone_paragraph.
      def context_body_style
        zone = @context.zone
        return nil unless zone

        if continued_zone?(zone)
          @mapping.paragraph_style(continued_key_for(zone))
        else
          key = body_key_for(zone)
          key && @mapping.paragraph_style(key)
        end
      end

      def heading_style(level)
        if @context.in_annex
          @mapping.annex_heading_style(level) || @mapping.heading_style(level)
        else
          @mapping.heading_style(level)
        end
      end

      def heading_style!(level)
        value = heading_style(level)
        return value if value

        raise UnknownStyleError.new(
          "heading#{level}", role: :heading_style, context: @context
        )
      end

      def figure_title_style
        key = @context.in_annex ? :figure_title_annex : :figure_title
        @mapping.paragraph_style(key)
      end

      # Paragraph style for an image. Inside a figure zone, the
      # reference DOCX uses FigureGraphic for the image paragraph
      # regardless of width. Outside figures (e.g. standalone
      # <image> in body), Era C's Dimension50/75/100 styles scale
      # the image cell to body width.
      def image_paragraph_style(width_pct)
        if @context.zone == :figure
          return @mapping.paragraph_style(:figure_graphic)
        end

        key = self.class.dimension_key_for(width_pct)
        @mapping.paragraph_style(key)
      end

      # Width breakpoints as a pure-function class method so tests
      # can verify dimension selection without conversion context.
      FULL_WIDTH_THRESHOLD = 90
      MEDIUM_WIDTH_THRESHOLD = 60

      def self.dimension_key_for(pct)
        return :dimension100 if pct.nil?
        return :dimension100 if pct >= FULL_WIDTH_THRESHOLD
        return :dimension75 if pct >= MEDIUM_WIDTH_THRESHOLD

        :dimension50
      end

      def table_title_style
        key = @context.in_annex ? :table_title_annex : :table_title
        @mapping.paragraph_style(key)
      end

      def numbering_id(key)
        @mapping.numbering_id(key)
      end

      def numbering_id!(key)
        value = @mapping.numbering_id(key)
        return value if value

        raise UnknownStyleError.new(key, role: :numbering, context: @context)
      end

      def auto_numbered_style?(style_id)
        @mapping.auto_numbered_style?(style_id)
      end

      def term_number_style
        @mapping.paragraph_style(:term_num)
      end

      # A span whose class names a mapped character styleId runs in that
      # style; other span classes carry no style.
      def span_class_style(class_attr)
        return nil unless class_attr

        build_span_class_cache[class_attr]
      end

      private

      # Single dispatch table: zone → semantic paragraph-style key.
      # MECE: each zone maps to exactly one body-style key.
      ZONE_BODY_STYLE = {
        body: :body_text,
        annex: :body_text,
        introduction: :body_text,
        note: :note_indent,
        example: :example_indent,
        formula: :formula_description,
        foreword: :foreword_text,
        bibliography: :biblio_text,
        normative: :normref,
        amend_description: :body_text,
        amend_newcontent: :amend_newcontent,
      }.freeze
      private_constant :ZONE_BODY_STYLE

      # Continuation styles for zones that split multi-paragraph bodies
      # into "initial" + "continued" variants. Only note and example
      # publish continued styleIds in Era C; other zones use the same
      # style for every paragraph.
      ZONE_BODY_CONTINUED_STYLE = {
        note: :note_indent_continued,
        example: :example_indent_continued,
      }.freeze
      private_constant :ZONE_BODY_CONTINUED_STYLE

      def normalize_class_key(class_attr)
        class_attr.to_s.to_sym
      end

      # A note in the body runs in Note / Notecontinued, as the submitted
      # ISO document does. Only a note nested in an example indents
      # (Noteindent / Noteindentcontinued), as quote_style1 does there.
      def body_key_for(zone)
        return :note if zone == :note && !@context.note_nested

        ZONE_BODY_STYLE.fetch(zone, nil)
      end

      def continued_key_for(zone)
        return :note_continued if zone == :note && !@context.note_nested

        ZONE_BODY_CONTINUED_STYLE.fetch(zone)
      end

      # True when the current paragraph is the 2nd+ in a zone that
      # publishes a continued body-style variant. The first paragraph
      # in the zone returns false and uses the base style.
      def continued_zone?(zone)
        ZONE_BODY_CONTINUED_STYLE.key?(zone) &&
          @context.zone_paragraph_count(zone).positive?
      end

      def build_span_class_cache
        @build_span_class_cache ||=
          @mapping.character_styles.values.to_h { |id| [id, id] }
      end
    end
  end
end
