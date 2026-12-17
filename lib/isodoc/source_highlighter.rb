# frozen_string_literal: true

require "semalume"

module IsoDoc
  # Semalume-backed sourcecode highlighter for the presentation XML pipeline.
  #
  # This phase preserves the legacy HTML output contract (token class
  # shortnames and line-table markup) so existing HTML/Word/PDF consumers and
  # stylesheets keep working while lexing and classification move to Semalume.
  module SourceHighlighter
    ROLE_SHORTNAMES = {
      "comment" => "c",
      "comment.block" => "cm",
      "comment.documentation" => "cd",
      "comment.hashbang" => "ch",
      "comment.line" => "c1",
      "comment.preprocessor" => "cp",
      "comment.preprocessor.file" => "cpf",
      "comment.special" => "cs",
      "entity.name" => "n",
      "entity.name.attribute" => "na",
      "entity.name.builtin" => "nb",
      "entity.name.builtin.pseudo" => "bp",
      "entity.name.class" => "nc",
      "entity.name.constant" => "no",
      "entity.name.decorator" => "nd",
      "entity.name.entity" => "ni",
      "entity.name.exception" => "ne",
      "entity.name.function" => "nf",
      "entity.name.function.magic" => "fm",
      "entity.name.label" => "nl",
      "entity.name.namespace" => "nn",
      "entity.name.other" => "nx",
      "entity.name.property" => "py",
      "entity.name.tag" => "nt",
      "entity.name.variable" => "nv",
      "entity.name.variable.class" => "vc",
      "entity.name.variable.global" => "vg",
      "entity.name.variable.instance" => "vi",
      "entity.name.variable.magic" => "vm",
      "invalid" => "err",
      "keyword" => "k",
      "keyword.constant" => "kc",
      "keyword.declaration" => "kd",
      "keyword.namespace" => "kn",
      "keyword.pseudo" => "kp",
      "keyword.reserved" => "kr",
      "keyword.type" => "kt",
      "keyword.variable" => "kv",
      "literal" => "l",
      "literal.date" => "ld",
      "markup" => "g",
      "markup.deleted" => "gd",
      "markup.emphasis" => "ge",
      "markup.emphasis.strong" => "ges",
      "markup.error" => "gr",
      "markup.heading" => "gh",
      "markup.inserted" => "gi",
      "markup.linenumber" => "gl",
      "markup.output" => "go",
      "markup.prompt" => "gp",
      "markup.strong" => "gs",
      "markup.subheading" => "gu",
      "markup.traceback" => "gt",
      "number" => "m",
      "number.binary" => "mb",
      "number.float" => "mf",
      "number.hex" => "mh",
      "number.integer" => "mi",
      "number.integer.long" => "il",
      "number.octal" => "mo",
      "number.other" => "mx",
      "operator" => "o",
      "operator.word" => "ow",
      "other" => "x",
      "punctuation" => "p",
      "punctuation.indicator" => "pi",
      "string" => "s",
      "string.affix" => "sa",
      "string.char" => "sc",
      "string.delimiter" => "dl",
      "string.documentation" => "sd",
      "string.escape" => "esc",
      "string.heredoc" => "sh",
      "string.interpolation" => "si",
      "string.other" => "sx",
      "string.quoted.backtick" => "sb",
      "string.quoted.double" => "s2",
      "string.quoted.single" => "s1",
      "string.regexp" => "sr",
      "string.symbol" => "ss",
      "text" => "",
      "whitespace" => "w",
    }.merge(
      # Vocabulary roles without a Rouge taxonomy counterpart (compatibility
      # fallback used only until the class vocabulary is migrated).
      "keyword.control" => "k",
      "punctuation.delimiter" => "p",
      "string.quoted" => "s",
      "entity" => "n",
      "entity.name.type" => "nc",
      "markup.link" => "n",
      "markup.list" => "p",
      "unparsed" => "err"
    ).freeze

    ESCAPE_PATTERN = /\{\^\^\{(.*?)\}\^\^\}/m
    HTML_ESCAPE = { "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", "\r" => "" }.freeze
    RawToken = Struct.new(:offset, :length, :role, :modifiers, keyword_init: true)
    RenderedToken = Struct.new(:text, :role, :modifiers, :raw, keyword_init: true)

    module_function

    def catalog
      @catalog ||= Semalume::Catalog.new
    end

    def reset_catalog!
      @catalog = nil
    end

    def formatter
      Formatter.new
    end

    def line_table_formatter
      LineTableFormatter.new
    end

    # Tokenizes a serialized sourcecode body (with `{^^{` / `>}^^}` markup
    # escapes) and returns rendered tokens with raw markup interleaved.
    def tokenize(source, lang)
      code, raws = split_escapes(source)
      tokens = code.empty? ? [] : lex_code(code, lang)
      interleave(tokens, code, raws)
    end

    def lex_code(code, lang)
      id = catalog.resolve_language(lang || "plaintext")
      return [RawToken.new(offset: 0, length: code.bytesize, role: "text", modifiers: [])] unless id

      stream = catalog.tokenize(id, code)
      stream.tokens.map do |token|
        RawToken.new(offset: token.offset, length: token.length,
                     role: token.role, modifiers: token.modifiers || [])
      end
    end

    def split_escapes(source)
      code_parts = []
      raws = []
      position = 0
      bytes = 0
      while (match = ESCAPE_PATTERN.match(source, position))
        before = source[position...match.begin(0)] || ""
        bytes += before.bytesize
        code_parts << before
        raws << { pos: bytes, text: match[1] }
        position = match.end(0)
      end
      code_parts << (source[position..] || "")
      [code_parts.join, raws]
    end

    def interleave(tokens, code, raws)
      out = []
      raw_index = 0
      tokens.each do |token|
        start_byte = token.offset
        end_byte = token.offset + token.length
        cursor = start_byte
        while raw_index < raws.length && raws[raw_index][:pos] <= cursor
          out << RenderedToken.new(text: raws[raw_index][:text], raw: true)
          raw_index += 1
        end
        while raw_index < raws.length && raws[raw_index][:pos] < end_byte
          boundary = raws[raw_index][:pos]
          if boundary > cursor
            out << RenderedToken.new(text: code.byteslice(cursor...boundary).to_s,
                                     role: token.role, modifiers: token.modifiers, raw: false)
          end
          out << RenderedToken.new(text: raws[raw_index][:text], raw: true)
          raw_index += 1
          cursor = boundary
        end
        next unless end_byte > cursor

        out << RenderedToken.new(text: code.byteslice(cursor...end_byte).to_s,
                                 role: token.role, modifiers: token.modifiers, raw: false)
      end
      while raw_index < raws.length
        out << RenderedToken.new(text: raws[raw_index][:text], raw: true)
        raw_index += 1
      end
      out
    end

    def shortname(token)
      return nil if token.raw

      ROLE_SHORTNAMES.fetch(token.role, "n")
    end

    def render_tokens(tokens)
      out = +""
      index = 0
      while index < tokens.length
        token = tokens[index]
        if token.raw
          out << token.text
          index += 1
          next
        end

        name = shortname(token)
        text = +""
        cursor = index
        while cursor < tokens.length && !tokens[cursor].raw && shortname(tokens[cursor]) == name
          text << tokens[cursor].text
          cursor += 1
        end
        rendered = escape_html(text)
        if name.nil? || name.empty?
          out << rendered
        else
          out << %(<span class="#{name}">#{rendered}</span>)
        end
        index = cursor
      end
      out
    end

    def escape_html(value)
      value.gsub(/[&<>\r]/, HTML_ESCAPE)
    end

    def token_lines(tokens)
      lines = []
      current = []
      tokens.each do |token|
        token.text.scan(/\n|[^\n]+/) do |chunk|
          if chunk == "\n"
            lines << current
            current = []
          else
            current << RenderedToken.new(text: chunk, role: token.role,
                                         modifiers: token.modifiers, raw: token.raw)
          end
        end
      end
      lines << current if current.any?
      lines
    end

    def format_line_table(tokens, table_class: "rouge-line-table",
                          gutter_class: "rouge-gutter", code_class: "rouge-code",
                          line_class: "lineno", line_id: "line-%i", start_line: 1)
      buffer = +%(<table class="#{table_class}"><tbody>)
      token_lines(tokens).each_with_index do |line_tokens, offset|
        lineno = start_line + offset
        buffer << %(<tr id="#{format(line_id, lineno)}" class="#{line_class}">)
        buffer << %(<td class="#{gutter_class} gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;">)
        buffer << %(<pre>#{lineno}</pre></td>)
        buffer << %(<td class="#{code_class}"><pre><code>)
        buffer << render_tokens(line_tokens)
        buffer << "\n</code></pre></td></tr>"
      end
      buffer << %(</tbody></table>)
      buffer
    end

    class Formatter
      def format(tokens)
        SourceHighlighter.render_tokens(tokens)
      end
    end

    class LineTableFormatter
      def format(tokens)
        SourceHighlighter.format_line_table(tokens)
      end
    end
  end
end
