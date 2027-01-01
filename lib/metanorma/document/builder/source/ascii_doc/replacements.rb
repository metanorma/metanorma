# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # The typographic substitutions AsciiDoc applies to text runs: the
          # replacement characters Asciidoctor substitutes before the macros
          # (ellipsis, dashes, arrows, copyright signs), which the Ceradoc
          # CoreModel leaves as written. The substitutions operate on
          # XML-escaped text and leave character references behind; the result
          # is decoded so the document model carries the characters.
          # Formatted spans are substituted before the replacements run in
          # AsciiDoc, so their text is not passed through here.
          #
          # The table is the AsciiDoc language's replacement table
          # (Asciidoctor::REPLACEMENTS), carried here so the model front end
          # does not load Asciidoctor's substitution machinery. Order is
          # significant: the entity restore rule must run last.
          class Replacements
            SPECIAL_CHARS_RX = /[<&>]/.freeze
            SPECIAL_CHARS = {
              ">" => "&gt;", "<" => "&lt;", "&" => "&amp;",
            }.freeze
            REPLACEABLE_TEXT_RX = /[&']|--|\.\.\.|\([CRT]M?\)/.freeze
            # restore entities
            ENTITY_RESTORE_RX = Regexp.new(
              '\\\\?(&)amp;((?:[a-zA-Z][a-zA-Z]+\d{0,2}|' \
              '#\d\d\d{0,4}|#x[\da-fA-F][\da-fA-F][\da-fA-F]{0,3});)',
            ).freeze
            REPLACEMENTS = [
              # (C)
              [/\\?\(C\)/, "&#169;", :none],
              # (R)
              [/\\?\(R\)/, "&#174;", :none],
              # (TM)
              [/\\?\(TM\)/, "&#8482;", :none],
              # foo -- bar (where either space character can be a newline);
              # necessarily drops the newline if the replacement ends a line
              [/(?: |\n|^|\\)--(?: |\n|$)/, "&#8201;&#8212;&#8201;", :none],
              # foo--bar
              [/(\p{Word})\\?--(?=\p{Word})/, "&#8212;&#8203;", :leading],
              # ellipsis
              [/\\?\.\.\./, "&#8230;&#8203;", :none],
              # right single quote
              [/\\?`'/, "&#8217;", :none],
              # apostrophe (inside a word)
              [/(\p{Alnum})\\?'(?=\p{Alpha})/, "&#8217;", :leading],
              # right arrow ->
              [/\\?-&gt;/, "&#8594;", :none],
              # right double arrow =>
              [/\\?=&gt;/, "&#8658;", :none],
              # left arrow <-
              [/\\?&lt;-/, "&#8592;", :none],
              # left double arrow <=
              [/\\?&lt;=/, "&#8656;", :none],
              # restore entities
              [ENTITY_RESTORE_RX, "", :bounding],
            ].freeze

            def self.apply(text)
              return text if text.nil? || text.empty?

              ::Metanorma::Utils.unescape_html(
                sub_replacements(sub_specialchars(text)),
              )
            end

            def self.sub_specialchars(text)
              return text unless SPECIAL_CHARS_RX.match?(text)

              text.gsub(SPECIAL_CHARS_RX, SPECIAL_CHARS)
            end

            def self.sub_replacements(text)
              return text unless REPLACEABLE_TEXT_RX.match?(text)

              REPLACEMENTS.each do |pattern, replacement, restore|
                text = text.gsub(pattern) do
                  do_replacement(Regexp.last_match, replacement, restore)
                end
              end
              text
            end

            def self.do_replacement(match, replacement, restore)
              captured = match[0]
              if captured.include?("\\")
                captured.sub("\\", "")
              elsif restore == :none
                replacement
              elsif restore == :bounding
                match[1] + replacement + match[2]
              else # :leading
                match[1] + replacement
              end
            end

            private_class_method :sub_specialchars, :sub_replacements,
                                 :do_replacement
          end
        end
      end
    end
  end
end
