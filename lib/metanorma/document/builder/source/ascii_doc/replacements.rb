# frozen_string_literal: true

require "asciidoctor"
require "htmlentities"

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
          class Replacements
            SUBSTITUTOR = Object.new.extend(Asciidoctor::Substitutors)
            ENTITIES = HTMLEntities.new

            def self.apply(text)
              return text if text.nil? || text.empty?

              ENTITIES.decode(
                SUBSTITUTOR.sub_replacements(SUBSTITUTOR.sub_specialchars(text)),
              )
            end
          end
        end
      end
    end
  end
end
