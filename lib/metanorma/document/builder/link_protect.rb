# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      # Pure string form of the legacy Standoc::LinkProtectPreprocessor
      # escaping, used for processor metadata attribute values: bare URLs
      # are wrapped in `link:++...++[]` so later AsciiDoc substitution does
      # not autolink them. No Asciidoctor runtime is involved.
      module LinkProtect
        extend self

        PASS_INLINE_MACROS = %w(pass pass-format identifier std-link stem)
          .join("|").freeze

        # The legacy pattern deliberately carries no /x-mode comments
        # (TruffleRuby's TRegex parser rejects them in this file).
        PASS_INLINE_MACRO_STR = <<~REGEX.freeze
          (
            \\b(?<![-\\\\])
            (?:
              (?:#{PASS_INLINE_MACROS}):[^\\s\\[]* |
              span: [^\\s\\[]*
            )
            \\[.*?(?<!\\\\)\\]
          )
        REGEX
        PASS_INLINE_MACRO_RX = /#{PASS_INLINE_MACRO_STR}/xo

        InlineLinkRx = %r((^|(?<![-\\])\blink:(?!\+)|\p{Blank}|&lt;|[<>\(\)\[\];"'])((?:https?|file|ftp|irc)://)(?:([^\s\[\]]+)(?:(\[(|.*?[^\\])\])|([^\s\[\]<]*([^\s,.?!\[\]<\)])))))m

        InlineLinkMacroRx1 = <<~REGEX.freeze
          (\\\\?)(\\b(?<!-)                  # optional backslash, no hyphen, word boundary
            (?:link|mailto):)              # link: or mailto:
          (?!\\+)                          # no link:+ passthrough
          (|[^:\\s\\[][^\\s\\[]*)          # link: ... up to [
          (\\[(|.*?[^\\\\])\\])            # [ ... ], no ]
        REGEX
        InlineLinkMacroRx = /#{InlineLinkMacroRx1}/x

        BRACKETS = {
          "<" => ">",
          "&lt;" => "&gt;",
          "[" => "]",
          '"' => '"',
          "'" => "'",
        }.freeze

        def escape_line(text, pass = false)
          !pass && text.include?(":") ? inlinelinkmacro(inlinelink(text)) : text
        end

        def pass_inline_split(text)
          text.split(PASS_INLINE_MACRO_RX).map do |item|
            PASS_INLINE_MACRO_RX.match?(item) ? item : yield(item)
          end.join
        end

        def inlinelink(text)
          text.include?("://") or return text
          /^\[.*\]\s*$/.match?(text) and return text

          pass_inline_split(text) { |item| inlinelink_escape(item) }
        end

        def inlinelink_escape(text)
          text.gsub(InlineLinkRx) do
            p = Regexp.last_match(1)
            s = Regexp.last_match(2)
            body = Regexp.last_match(3)
            suffix = Regexp.last_match(4).nil? ? "[]" : ""
            wrapper = Regexp.last_match(6)
            if (!/^(&lt;|[<(\["'])$/.match?(p) ||
                wrapper != BRACKETS[p]) && Regexp.last_match(4).nil?
              body += wrapper
              wrapper = ""
            end
            b = linkcontents_escape(Regexp.last_match(4))
            if p == "link:"
              "#{p}++#{s}#{body}++#{b}#{suffix}"
            else
              "#{p}link:++#{s}#{body}++#{b}#{suffix}#{wrapper}"
            end
          end
        end

        def linkcontents_escape(text)
          text.nil? and return nil

          text.gsub(InlineLinkRx) do
            esc = Regexp.last_match(1) == "link:" ? "" : "\\"
            x = Regexp.last_match(4) ||
              "#{Regexp.last_match(5)}#{Regexp.last_match(6)}"
            "#{Regexp.last_match(1)}#{esc}#{Regexp.last_match(2)}#{Regexp.last_match(3)}#{x}"
          end
        end

        def inlinelinkmacro(text)
          (text.include?("[") &&
            (text.include?("link:") || text.include?("ilto:"))) or return text

          pass_inline_split(text) do |item|
            item.gsub(InlineLinkMacroRx) do
              "#{Regexp.last_match(1)}#{Regexp.last_match(2)}" \
                "++#{Regexp.last_match(3)}++" \
                "#{linkcontents_escape(Regexp.last_match(4))}"
            end
          end
        end
      end
    end
  end
end
