module Metanorma
  module Utils
    # Deterministic, explicit typography rules for text nodes. Every rule is
    # listed here with an id, the trigger flags it needs, its pattern,
    # replacement and a description. No XML/HTML parsing is involved.
    #
    # The English-specific contraction rules from Sterile 1.0.28 were
    # deliberately not carried over; language-aware suggestions belong
    # elsewhere (kotoshu).
    module SmartFormat
      APOSTROPHE = 1 << 0
      QUOTE = 1 << 1
      DASH = 1 << 2
      DOT = 1 << 3
      PAREN = 1 << 4
      X = 1 << 5
      CJK_TEXT = 1 << 6

      ASCII_TRIGGER_PATTERN = /['"\-()]|\.\.\.|\d[x]\d/
      UNICODE_TRIGGER_PATTERN = /['"\-()—–\u200a]|\.\.\.|\d[x]\d/
      APOSTROPHE_PATTERN = /'/
      QUOTE_PATTERN = /"/
      DASH_PATTERN = /--| - |[—–]/
      DOT_PATTERN = /\.\.\./
      PAREN_PATTERN = /\(/
      MULTIPLY_PATTERN = /\d[x]\d/
      HAIR_SPACE_PATTERN = /\u200a/
      CJK_PATTERN = /(?:#{Metanorma::Utils::CJK})/

      RULES = [
        [
          "spaced-dash",
          DASH,
          / --? /,
          "\u2009—\u2009",
          "A hyphen or double hyphen flanked by spaces becomes an em dash with thin spaces.",
        ],
        [
          "double-hyphen",
          DASH,
          /--/,
          "—",
          "A double hyphen becomes an em dash.",
        ],
        [
          "cjk-space-before-quote",
          CJK_TEXT,
          /(#{Metanorma::Utils::CJK})(["'])/,
          "\\1\u200a\\2",
          "Insert a hair space between a CJK character and a following straight quote so the quote rules see a boundary.",
        ],
        [
          "cjk-space-after-quote",
          CJK_TEXT,
          /(["'])(#{Metanorma::Utils::CJK})/,
          "\\1\u200a\\2",
          "Insert a hair space between a straight quote and a following CJK character so the quote rules see a boundary.",
        ],
        [
          "apostrophe-midword",
          APOSTROPHE,
          /(\S)'([^\'\p{Zs}])/,
          "\\1’\\2",
          "An apostrophe between two non-space characters becomes a closing apostrophe.",
        ],
        [
          "double-quote-open-after-space",
          QUOTE,
          /([\p{Zs}])"(?!\s)/,
          "\\1“\\2",
          "A double quote after a space becomes an opening double quote unless followed by a space.",
        ],
        [
          "double-quote-close-before-space",
          QUOTE,
          /"(\p{Zs})/,
          "”\\1",
          "A double quote before a space becomes a closing double quote.",
        ],
        [
          "apostrophe-before-year",
          APOSTROPHE,
          /'(\d{2})(?![\p{Word}‘’'])/,
          "’\\1",
          "A single quote before a two-digit year or decade becomes a closing apostrophe unless a word character or quote follows.",
        ],
        [
          "single-quote-close-before-space-dot",
          APOSTROPHE,
          /'([\p{Zs}.])/,
          "’\\1",
          "A single quote before a space or period becomes a closing apostrophe.",
        ],
        [
          "ellipsis",
          DOT,
          /\.\.\./,
          "…",
          "Three periods become an ellipsis.",
        ],
        [
          "double-quote-open-after-dash",
          DASH | QUOTE,
          /([—–])"(?![\p{Z}\s,;:!?)\]—–]|\.(?![\p{Z}\s]?\.)|\z)/,
          "\\1“",
          "A double quote after an en or em dash becomes an opening double quote unless followed by closing punctuation or end of text.",
        ],
        [
          "single-quote-open-after-dash",
          DASH | APOSTROPHE,
          /([—–])\'(?![\p{Z}\s,;:!?)\]—–\d]|\.(?![\p{Z}\s]?\.)|\z)/,
          "\\1‘",
          "A single quote after an en or em dash becomes an opening single quote unless followed by closing punctuation, a digit, or end of text.",
        ],
        [
          "trademark-tm-lowercase",
          PAREN,
          /\(tm\)/,
          "™",
          "The lowercase (tm) notation becomes the trademark sign.",
        ],
        [
          "trademark-tm-uppercase",
          PAREN,
          /\(TM\)/,
          "™",
          "The uppercase (TM) notation becomes the trademark sign.",
        ],
        [
          "copyright-c-before-number",
          PAREN,
          /\([cC]\)(?=[\p{Z}\s]*\d)/,
          "©",
          "A (c) or (C) notation followed by a number becomes the copyright sign.",
        ],
        [
          "registered-r-attached",
          PAREN,
          /(?<=[^\p{Z}\s(])\([rR]\)/,
          "®",
          "An (r) or (R) notation attached to a preceding word becomes the registered sign.",
        ],
        [
          "double-quoted-slash",
          QUOTE,
          /"\/"/,
          "”/“",
          "A slash enclosed in double quotes becomes a closing double quote, slash, opening double quote sequence.",
        ],
        [
          "single-quoted-slash",
          APOSTROPHE,
          /'\/'/,
          "’/‘",
          "A slash enclosed in single quotes becomes a closing apostrophe, slash, opening single quote sequence.",
        ],
        [
          "double-quote-close-before-colon-semicolon",
          QUOTE,
          /"([:;])/,
          "”\\1",
          "A double quote before a colon or semicolon becomes a closing double quote.",
        ],
        [
          "single-quote-open-after-space-bracket",
          APOSTROPHE,
          /([\p{Z}\s]|&nbsp;|\A|"|\(|\[)\'/,
          "\\1‘",
          "A single quote after a space, line start, double quote or open bracket becomes an opening single quote.",
        ],
        [
          "apostrophe-midword-strict",
          APOSTROPHE,
          /(\S)\'([^\'\s])/,
          "\\1’\\2",
          "An apostrophe between two non-space characters becomes a closing apostrophe.",
        ],
        [
          "double-quote-open-after-space-bracket",
          QUOTE,
          /([\p{Z}\s]|&nbsp;|\A|\(|\[)"(?![\p{Z}\s]|&nbsp;)/,
          "\\1“",
          "A double quote after a space, line start or open bracket becomes an opening double quote unless followed by a space.",
        ],
        [
          "double-quote-close",
          QUOTE,
          /"(\s|\S|\Z)/,
          "”\\1",
          "Any remaining double quote becomes a closing double quote.",
        ],
        [
          "single-quote-close",
          APOSTROPHE,
          /\'([\s.]|\Z)/,
          "’\\1",
          "A single quote before a space, period or end of text becomes a closing apostrophe.",
        ],
        [
          "numeric-multiplication",
          X,
          /(\b[1-9]\d*|0)x([1-9]\d*|0\b)/,
          "\\1×\\2",
          "A lowercase x between two integers becomes a multiplication sign.",
        ],
        [
          "cjk-trim-space-after",
          CJK_TEXT,
          /(#{Metanorma::Utils::CJK})\u200a/,
          "\\1",
          "Remove the temporary hair space after a CJK character.",
        ],
        [
          "cjk-trim-space-before",
          CJK_TEXT,
          /\u200a(#{Metanorma::Utils::CJK})/,
          "\\1",
          "Remove the temporary hair space before a CJK character.",
        ],
      ].freeze

      def self.triggers?(text)
        (text.ascii_only? ? ASCII_TRIGGER_PATTERN : UNICODE_TRIGGER_PATTERN)
          .match?(text)
      end

      def self.apply(text)
        text = text.to_s
        return text unless triggers?(text)

        flags = 0
        flags |= APOSTROPHE if text.match?(APOSTROPHE_PATTERN)
        flags |= QUOTE if text.match?(QUOTE_PATTERN)
        flags |= DASH if text.match?(DASH_PATTERN)
        flags |= DOT if text.match?(DOT_PATTERN)
        flags |= PAREN if text.match?(PAREN_PATTERN)
        flags |= X if text.match?(MULTIPLY_PATTERN)
        if ((flags & (APOSTROPHE | QUOTE)) != 0 ||
            text.match?(HAIR_SPACE_PATTERN)) && !text.ascii_only? &&
            text.match?(CJK_PATTERN)
          flags |= CJK_TEXT
        end
        return text if flags.zero?

        result = text.dup
        RULES.each do |_id, guard, pattern, replacement, _description|
          (guard & flags) == guard or next
          result.gsub!(pattern, replacement)
        end
        result
      end
    end
  end
end
