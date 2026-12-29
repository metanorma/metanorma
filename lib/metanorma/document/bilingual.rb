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
      def merge(zh_html, en_html)
        Merger.new(zh_html, en_html).merge
      end

      # Merge two rendered HTML files and write +output+ (default: the
      # zh file's "-bilingual.html" sibling). Returns the HTML written.
      def merge_files(zh_path, en_path, output: nil)
        output ||= default_output_path(zh_path)
        html = merge(File.read(zh_path), File.read(en_path))
        File.write(output, html)
        html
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
