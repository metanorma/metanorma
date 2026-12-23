# frozen_string_literal: true

require "json"
require "semalume"

module Metanorma
  module Html
    # Semalume-backed sourcecode highlighting for the document HTML
    # renderer. Tokenization and classification come from the Semalume
    # engine; the emitted spans carry the theme class prefix (sl-*) and
    # the theme stylesheet is added to the page by BaseRenderer.
    module SourceHighlighter
      THEME_FILE = File.expand_path(
        "../../../data/semalume/themes/document.dark.smlt.json", __dir__
      )
      Ractor.make_shareable(THEME_FILE)
      HTML_ESCAPE = { "&" => "&amp;", "<" => "&lt;", ">" => "&gt;",
                      "\r" => "" }.freeze

      module_function

      def catalog
        Metanorma::Context.current.fetch(:metanorma_html_semalume_catalog) do
          Semalume::Catalog.new
        end
      end

      def reset_catalog!
        Metanorma::Context.current.reset!(:metanorma_html_semalume_catalog)
      end

      def theme_name(theme = nil)
        name = theme || ENV.fetch("SEMALUME_THEME", nil)
        name.nil? || name.to_s.empty? ? THEME_FILE : name
      end

      def theme_json(theme = nil)
        catalog.theme_json(theme_name(theme))
      end

      def theme_prefix(theme = nil)
        JSON.parse(theme_json(theme)).dig("media", "html", "class_prefix") ||
          "sl-"
      rescue StandardError
        "sl-"
      end

      def css(theme: nil, scope: nil)
        catalog.css(theme: theme_name(theme), scope: scope)
      end

      # Highlights +text+ as +lang+ and returns the span HTML. Text in an
      # unknown language (or nil/empty text) passes through escaped
      # without token classes.
      def highlight(text, lang: nil, theme: nil)
        text = text.to_s
        return "" if text.empty?

        id = catalog.resolve_language(lang)
        return escape_html(text) unless id

        spans = semantic_spans(id, text, theme)
        render_html(text, spans, theme)
      rescue StandardError
        escape_html(text)
      end

      def semantic_spans(language_id, text, theme)
        payload = catalog.runtime(language_id).present_json(
          text,
          theme_json: theme_json(theme),
          vocabulary_json: catalog.vocabulary_json,
        )
        JSON.parse(payload).fetch("spans", [])
      end

      def render_html(text, spans, theme = nil)
        prefix = theme_prefix(theme)
        out = +""
        cursor = 0
        spans.each do |span|
          offset = span["offset"].to_i
          length = span["length"].to_i
          if offset > cursor
            out << escape_html(text.byteslice(cursor...offset).to_s)
          end
          out << token_span(text.byteslice(offset, length).to_s, span, prefix)
          cursor = offset + length
        end
        out << escape_html(text.byteslice(cursor..).to_s) if cursor < text.bytesize
        out
      end

      def token_span(token_text, span, prefix)
        classes = ["#{prefix}#{span['role'].to_s.tr('.', '-')}"]
        Array(span["modifiers"]).each do |modifier|
          classes << "#{prefix}mod-#{modifier}"
        end
        %(<span class="#{classes.join(' ')}">#{escape_html(token_text)}</span>)
      end

      def escape_html(text)
        text.gsub(/[&<>\r]/, HTML_ESCAPE)
      end
    end
  end
end
