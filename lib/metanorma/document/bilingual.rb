# frozen_string_literal: true

module Metanorma
  module Document
    # Native bilingual HTML reader: pairs the clause structure of a
    # per-language rendered HTML pair (<stem>-zh.html / <stem>-en.html)
    # and emits one side-by-side edition (<stem>-bilingual.html) with a
    # zh / en / both language toggle.
    #
    # The merged page keeps the single-language reader's chrome (head,
    # header, theme, sidebar TOC, scripts); the English TOC is added to
    # the sidebar and follows the selected language.
    module Bilingual
      autoload :Chrome, "metanorma/document/bilingual/chrome"
      autoload :Merger, "metanorma/document/bilingual/merger"

      module_function

      # Merge two rendered HTML documents; returns the bilingual HTML.
      # +labels+ overrides the bilingual bar chrome labels (default: the
      # zh page's document i18n labels, then Chrome::LABELS);
      # +alternates+ ([{lang:, href:}]) emits the sibling-edition
      # <link rel="alternate" hreflang> entries in the merged head.
      def merge(zh_html, en_html, labels: nil, alternates: nil)
        Merger.new(zh_html, en_html, labels: labels,
                                     alternates: alternates).merge
      end

      # Merge two rendered HTML files and write +output+ (default: the
      # zh file's "-bilingual.html" sibling). Returns the HTML written.
      # The sibling-edition alternates default to the pair's own files.
      def merge_files(zh_path, en_path, output: nil, labels: nil,
        alternates: nil)
        output ||= default_output_path(zh_path)
        zh_html = File.read(zh_path)
        en_html = File.read(en_path)
        if alternates.nil?
          alternates = pair_alternates(zh_path, en_path, zh_html, en_html)
        end
        html = merge(zh_html, en_html, labels: labels, alternates: alternates)
        File.write(output, html)
        html
      end

      # The sibling-edition alternates for a rendered pair: each page by
      # its file name and the language its <html lang> declares.
      def pair_alternates(zh_path, en_path, zh_html, en_html)
        pages = [[zh_path, zh_html, "zh"], [en_path, en_html, "en"]]
        pages.map do |path, html, fallback|
          { lang: html_lang(html) || fallback, href: File.basename(path) }
        end
      end

      # The language declared on the rendered page's <html> element.
      def html_lang(html)
        lang = html.to_s[/<html\b[^>]*\blang=["']([^"']+)["']/i, 1]
        lang.to_s.strip.empty? ? nil : lang
      end

      # <stem>-zh.html → <stem>-bilingual.html.
      def default_output_path(zh_path)
        path = zh_path.to_s
        if path.end_with?("-zh.html")
          path.sub(/-zh\.html\z/, "-bilingual.html")
        elsif path.end_with?(".html")
          path.sub(/\.html\z/, "-bilingual.html")
        else
          "#{path}-bilingual.html"
        end
      end
    end
  end
end
