# frozen_string_literal: true

require "json"
require "moxml"

module Metanorma
  module Document
    module Bilingual
      # Merges a per-language HTML pair (<stem>-zh.html / <stem>-en.html)
      # into the bilingual reader.
      #
      # Pairing: the top-level content blocks of the two documents are
      # aligned by their Metanorma section identity — the shared section
      # id/anchor when the pair carries the same id, else the section's
      # structural key (cover, foreword, numbered clause "num:1.2",
      # annex letter "annex:A", bibliography, ...). An LCS alignment
      # pairs the two sequences when at least ALIGN_THRESHOLD of the
      # larger document's blocks pair; otherwise the pair falls back to a
      # whole-document language toggle (no bogus clause pairing).
      #
      # The zh document supplies the page shell (head, header, sidebar
      # TOC, theme and reader scripts), so the bilingual page shares the
      # single-language reader chrome; the English TOC is added to the
      # sidebar and follows the selected language. Clause-aligned pages
      # wrap each paired row in a two-column grid; the sticky language
      # bar switches both / zh / en.
      class Merger
        ALIGN_THRESHOLD = 0.9

        # The zh page's document i18n label map (window.MN_LABELS,
        # emitted by the HTML shell template).
        PAGE_LABELS_RE = %r{
          window\.MN_LABELS\s*=\s*(\{.*?\})\s*;?\s*</script>
        }mx

        # Outcome of the last merge: "pair" (clause-aligned parallel
        # edition) or "toggle" (whole-document language switch).
        attr_reader :mode, :pairs, :zh_only, :en_only

        def initialize(zh_html, en_html, labels: nil, alternates: nil)
          @zh_html = zh_html.to_s
          @en_html = en_html.to_s
          @labels = if labels.nil?
                      page_labels(@zh_html)
                    else
                      normalize_labels(labels)
                    end
          @alternates = alternates
        end

        # Returns the merged bilingual HTML string.
        def merge
          zh_doc = moxml.parse_html(@zh_html)
          en_doc = moxml.parse_html(@en_html)
          zh_root = content_root(zh_doc)
          en_root = content_root(en_doc)
          zh_nodes = zh_root.elements.to_a
          en_nodes = en_root.elements.to_a

          aligned = merge_sections!(zh_doc, zh_root, zh_nodes, en_nodes)
          copy_en_toc!(zh_doc, en_doc)
          add_chrome!(zh_doc, aligned: aligned)
          zh_doc.to_html
        end

        # A one-line report of the last merge, e.g.
        # "mode=pair pairs=12 zh-only=1 en-only=0".
        def summary
          case mode
          when "pair"
            "mode=pair pairs=#{@pairs} zh-only=#{@zh_only} " \
              "en-only=#{@en_only}"
          when "toggle"
            "mode=toggle zh=#{@zh_only} en=#{@en_only}"
          else ""
          end
        end

        private

        def moxml
          @moxml ||= Moxml.new
        end

        # The container holding the document's top-level content blocks:
        # the renderer's .main-section wrapper (a <main> in the legacy
        # output, a <div> inside main.doc-content in the current one).
        def content_root(doc)
          doc.at_css("main.main-section") ||
            doc.at_css("main .main-section") ||
            doc.at_css(".main-section") ||
            doc.at_css("main.doc-content") ||
            doc.at_css("main") ||
            doc.at_css("body")
        end

        # Where the language bar is inserted: the top of the content
        # column, ahead of the .main-section block.
        def chrome_target(doc)
          doc.at_css("main.doc-content") ||
            doc.at_css(".doc-content") ||
            doc.at_css("main.main-section") ||
            doc.at_css("main") ||
            doc.at_css("body")
        end

        # ---- section pairing -----------------------------------------

        def merge_sections!(zh_doc, zh_root, zh_nodes, en_nodes)
          shared = shared_ids(zh_nodes, en_nodes)
          matches = align_keys(
            zh_nodes.map { |node| section_identity(node, shared) },
            en_nodes.map { |node| section_identity(node, shared) },
          )
          max = [zh_nodes.size, en_nodes.size].max
          aligned = !zh_nodes.empty? &&
            matches.size >= (ALIGN_THRESHOLD * max).ceil

          if aligned
            pair_rows!(zh_doc, zh_root, zh_nodes, en_nodes, matches)
          else
            toggle_rows!(zh_root, zh_nodes, en_nodes)
          end
          aligned
        end

        # The shared Metanorma section ids: an id carried by both
        # documents at the content level identifies the same section in
        # both languages and pairs first.
        def shared_ids(zh_nodes, en_nodes)
          zh_ids = zh_nodes.filter_map { |node| node["id"] }
          en_ids = en_nodes.filter_map { |node| node["id"] }
          zh_ids & en_ids
        end

        def section_identity(node, shared)
          id = node["id"]
          return "id:#{id}" if id && shared.include?(id)

          section_key(node)
        end

        def pair_rows!(zh_doc, zh_root, zh_nodes, en_nodes, matches)
          rows = alignment_rows(zh_nodes.size, en_nodes.size, matches)
          wrappers = rows.map do |kind, a, b|
            case kind
            when :both then build_pair(zh_doc, zh_nodes[a], en_nodes[b])
            when :zh then build_solo(zh_doc, zh_nodes[a], "zh")
            else build_solo(zh_doc, en_nodes[a], "en")
            end
          end
          zh_root.elements.to_a.each(&:remove)
          wrappers.each { |wrapper| zh_root.add_child(wrapper) }
          @mode = "pair"
          @pairs = matches.size
          @zh_only = rows.count { |row| row.first == :zh }
          @en_only = rows.count { |row| row.first == :en }
        end

        def toggle_rows!(zh_root, zh_nodes, en_nodes)
          zh_nodes.each { |node| node["data-mn-bilingual-lang"] = "zh" }
          en_nodes.each do |node|
            prefix_en_ids!(node)
            node["data-mn-bilingual-lang"] = "en"
            zh_root.add_child(node)
          end
          @mode = "toggle"
          @pairs = 0
          @zh_only = zh_nodes.size
          @en_only = en_nodes.size
        end

        def alignment_rows(zh_size, en_size, matches)
          rows = []
          zi = 0
          ei = 0
          matches.each do |a, b|
            while zi < a
              rows << [:zh, zi]
              zi += 1
            end
            while ei < b
              rows << [:en, ei]
              ei += 1
            end
            rows << [:both, a, b]
            zi = a + 1
            ei = b + 1
          end
          while zi < zh_size
            rows << [:zh, zi]
            zi += 1
          end
          while ei < en_size
            rows << [:en, ei]
            ei += 1
          end
          rows
        end

        # Structural identity of a content block: the section number
        # ("num:1.2"), annex letter ("annex:A"), fixed front/back matter
        # names, or a normalized title fragment for unnumbered blocks.
        def section_key(node)
          cls = node["class"].to_s
          return "cover" if cls.include?("title-section")
          return "sep" if node.name == "hr"
          return "theme-intro" if cls.include?("theme-intro")
          return "doc-title" if node.name == "p" && cls.include?("doc-title")

          h = node.at_css("h1,h2,h3,h4,h5,h6")
          head = normalize(h ? h.text : node.text.to_s[0, 120])
          return "contents" if head =~ /\A(目 ?次|Contents)\b/i
          return "foreword" if head =~ /\A(前 ?言|Foreword)\b/i
          return "introduction" if head =~ /\A(引 ?言|Introduction)\b/i
          return "references" if head =~ /\A(参考文献|Bibliography|References)\b/i
          return "index" if head =~ /\A(索 ?引|Index)\b/i

          bare = head.sub(/\A\d+(?:\.\d+)*\s*/, "")
          if bare =~ /\A(?:附录|Annex)\s*([A-Z])\b/i
            return "annex:#{Regexp.last_match(1).upcase}"
          end
          return "num:#{Regexp.last_match(1)}" if head =~ /\A(\d+(?:\.\d+)*)\b/

          "other:#{head[0, 16]}"
        end

        def normalize(text)
          text.to_s.tr("　", " ").gsub(/\s+/, " ").strip
        end

        # Longest-common-subsequence alignment of the two section key
        # sequences; returns [[zh_index, en_index], ...].
        def align_keys(zh_keys, en_keys)
          m = zh_keys.size
          n = en_keys.size
          dp = Array.new(m + 1) { Array.new(n + 1, 0) }
          (1..m).each do |i|
            (1..n).each do |j|
              dp[i][j] = if zh_keys[i - 1] == en_keys[j - 1]
                           dp[i - 1][j - 1] + 1
                         else
                           [dp[i - 1][j], dp[i][j - 1]].max
                         end
            end
          end
          pairs = []
          i = m
          j = n
          while i.positive? && j.positive?
            if zh_keys[i - 1] == en_keys[j - 1]
              pairs.unshift([i - 1, j - 1])
              i -= 1
              j -= 1
            elsif dp[i - 1][j] >= dp[i][j - 1]
              i -= 1
            else
              j -= 1
            end
          end
          pairs
        end

        # ---- bilingual wrapper markup ---------------------------------

        def prefix_en_ids!(node)
          node.traverse do |el|
            next unless el.element?

            if (id = el["id"])
              el["id"] = "en-#{id}"
            end
            if el.name == "a" && (href = el["href"]) && href.start_with?("#")
              el["href"] = "#en-#{href[1..]}"
            end
          end
          node
        end

        def make_lang(doc, node, lang)
          wrap = doc.create_element("div")
          wrap["class"] = "mn-bilingual-lang mn-bilingual-lang-#{lang}"
          wrap["lang"] = lang
          wrap.add_child(node)
          wrap
        end

        def build_pair(doc, zh_node, en_node)
          wrapper = doc.create_element("div")
          wrapper["class"] = "mn-bilingual-pair"
          if zh_node["id"]
            wrapper["id"] = zh_node["id"]
            zh_node.remove_attribute("id")
          end
          wrapper.add_child(make_lang(doc, zh_node, "zh"))
          wrapper.add_child(make_lang(doc, prefix_en_ids!(en_node), "en"))
          wrapper
        end

        def build_solo(doc, node, lang)
          wrapper = doc.create_element("div")
          wrapper["class"] = "mn-bilingual-pair mn-bilingual-pair-solo " \
                             "mn-bilingual-solo-#{lang}"
          wrapper["data-mn-bilingual-solo"] = lang
          node = prefix_en_ids!(node) if lang == "en"
          wrapper.add_child(make_lang(doc, node, lang))
          tag = doc.create_element("div")
          tag["class"] = "mn-bilingual-solo-tag"
          key = lang == "zh" ? "bilingual_solo_zh" : "bilingual_solo_en"
          tag["data-mn-label"] = key
          tag.text = Chrome::LABELS[key]
          wrapper.add_child(tag)
          wrapper
        end

        # The English TOC joins the zh sidebar; its entries point at the
        # en- prefixed anchors and show only in the English view.
        def copy_en_toc!(zh_doc, en_doc)
          znav = zh_doc.at_css("nav.toc-nav")
          enav = en_doc.at_css("nav.toc-nav")
          return unless znav && enav

          zul = znav.at_css("ul.toc-list")
          eul = enav.at_css("ul.toc-list")
          return unless zul && eul

          zul["class"] = "#{zul['class']} mn-bilingual-toc-zh"
          eul["class"] = "#{eul['class']} mn-bilingual-toc-en"
          eul.css("a.toc-link").each do |a|
            t = a["data-target"]
            a["data-target"] = "en-#{t}" if t
            h = a["href"]
            a["href"] = "#en-#{h[1..]}" if h && h.start_with?("#")
          end
          znav.add_child(eul)
        end

        # ---- reader chrome --------------------------------------------

        def add_chrome!(doc, aligned:)
          bar = fragment(doc, Chrome::BAR).find do |node|
            node.element? && node["id"] == "mn-bilingual-bar"
          end
          if bar && !aligned
            bar.at_css("button[data-view=both]")&.remove
            bar["data-mode"] = "toggle"
          end
          chrome_target(doc)&.add_first_child(bar) if bar
          fragment(doc, Chrome::STYLE).each do |node|
            doc.at_css("head")&.add_child(node)
          end
          body = doc.at_css("body")
          view_class = aligned ? "mn-bilingual-view-both" \
            : "mn-bilingual-view-zh"
          if body
            body["class"] = [body["class"], view_class]
              .compact.reject(&:empty?).join(" ")
          end
          fragment(doc, Chrome::SCRIPT).each do |node|
            body&.add_child(node)
          end
          apply_labels!(doc)
          add_alternates!(doc, @alternates) if @alternates.is_a?(Array)
        end

        # ---- bilingual chrome labels and alternates ------------------

        # The bilingual bar's labels from the zh page's window.MN_LABELS
        # (the document i18n table), restricted to the bar's keys.
        def page_labels(html)
          json = html[PAGE_LABELS_RE, 1] or return {}
          normalize_labels(JSON.parse(json))
        rescue JSON::ParserError
          {}
        end

        def normalize_labels(labels)
          return {} unless labels.is_a?(Hash)

          Chrome::LABELS.each_key.with_object({}) do |key, out|
            value = labels[key].nil? ? labels[key.to_sym] : labels[key]
            out[key] = value if value.is_a?(String) && !value.empty?
          end
        end

        # Substitute the bilingual chrome labels: every element carrying a
        # data-mn-label* key takes the translated string from the labels
        # map, the static default text staying when the map has no entry.
        # The runtime script also applies window.MN_LABELS, so a page whose
        # labels come from the rendered document i18n table is covered
        # either way.
        def apply_labels!(doc)
          return if @labels.empty?

          doc.traverse do |el|
            next unless el.element?

            if (key = el["data-mn-label"]) && (text = @labels[key])
              el.text = text
            end
            if (key = el["data-mn-label-title"]) && (text = @labels[key])
              el["title"] = text
            end
            if (key = el["data-mn-label-aria"]) && (text = @labels[key])
              el["aria-label"] = text
            end
          end
        end

        # Adds the sibling-edition <link rel="alternate" hreflang> entries
        # the merger knows about (the pair files) to the merged head. The
        # zh page's own head alternates (e.g. a site chrome's list) are
        # kept: a language already listed is not duplicated.
        def add_alternates!(doc, alternates)
          head = doc.at_css("head") or return
          listed = doc.css('link[rel="alternate"][hreflang]')
            .map { |l| l["hreflang"].to_s }
          alternates.each do |alt|
            lang = (alt[:lang] || alt["lang"]).to_s
            href = (alt[:href] || alt["href"]).to_s
            next if lang.empty? || href.empty? || listed.include?(lang)

            link = doc.create_element("link")
            link["rel"] = "alternate"
            link["hreflang"] = lang
            link["href"] = href
            head.add_child(link)
            listed << lang
          end
        end

        def fragment(doc, html)
          doc.context.parse_html_fragment(html).children
        end
      end
    end
  end
end
