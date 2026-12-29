# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/document/cli"

RSpec.describe Metanorma::Document::Bilingual do
  def section(id, title, body = "text")
    %(<div id="#{id}"><h1>#{title}</h1><p>#{body}</p></div>)
  end

  def cover(id, title)
    %(<section class="title-section" id="#{id}"><h1>#{title}</h1></section>)
  end

  def numbered(lang, count)
    (1..count).map do |n|
      title = lang == "zh" ? "#{n} 第#{n}条" : "#{n} Clause #{n}"
      section("#{lang == 'zh' ? 'z' : 'e'}#{n}", title)
    end.join
  end

  def toc_entries(lang, entries)
    links = entries.map do |id, text|
      %(<li><a href="##{id}" class="toc-link" data-target="#{id}">#{text}</a></li>)
    end.join
    <<~HTML
      <nav class="toc-nav"><ul class="toc-list">#{links}</ul></nav>
    HTML
  end

  # A rendered Metanorma reader page: the zh document supplies the chrome
  # (head, header settings, sidebar TOC, reader labels script).
  def page(lang:, sections:, toc: [], title: "Doc")
    <<~HTML
      <!DOCTYPE html>
      <html lang="#{lang}">
      <head><title>#{title}</title><style id="reader-style">:root{}</style></head>
      <body>
      <header class="doc-header"><button id="settings-toggle" aria-label="Reader settings">s</button></header>
      <div class="doc-layout">
      <aside class="toc-sidebar" id="toc-sidebar" aria-label="Table of contents">
      <h2 class="toc-heading">Contents</h2>
      #{toc_entries(lang, toc)}
      </aside>
      <main class="doc-content" id="doc-content" role="main">
      <div class="main-section">#{sections}</div>
      </main>
      </div>
      <script>window.MN_LABELS = {"search_document":"Search"};</script>
      </body>
      </html>
    HTML
  end

  def aligned_pair(extra_zh: "")
    zh_sections = cover("zhcover", "封面") +
      "<hr class=\"cover-separator\">" +
      section("zhforeword", "前　言") +
      section("zhcontents", "目　次") +
      numbered("zh", 10) +
      extra_zh
    en_sections = cover("ecover", "Cover") +
      "<hr class=\"cover-separator\">" +
      section("eforeword", "Foreword") +
      section("econtents", "Contents") +
      section("e1", "1 Clause 1", %(see <a href="#e2">clause 2</a>)) +
      (2..10).map { |n| section("e#{n}", "#{n} Clause #{n}") }.join
    zh_toc = [["zc1", "1 第一条"], ["zc2", "2 第二条"]]
    en_toc = [["ec1", "1 Clause 1"], ["ec2", "2 Clause 2"]]
    [
      page(lang: "zh", sections: zh_sections, toc: zh_toc),
      page(lang: "en", sections: en_sections, toc: en_toc),
    ]
  end

  let(:merger_class) { described_class::Merger }

  describe "a clause-aligned pair" do
    let(:merger) do
      zh, en = aligned_pair
      merger_class.new(zh, en)
    end
    let(:html) { merger.merge }

    before { html }

    it "pairs the sections into the parallel layout" do
      expect(merger.mode).to eq("pair")
      expect(merger.pairs).to eq(14)
      expect(merger.zh_only).to eq(0)
      expect(merger.en_only).to eq(0)
      expect(html).to include('class="mn-bilingual-bar" id="mn-bilingual-bar" data-mode="pair"')
      expect(html.scan('class="mn-bilingual-pair"').size).to eq(14)
      expect(html).to include('class="mn-bilingual-lang mn-bilingual-lang-zh" lang="zh"')
      expect(html).to include('class="mn-bilingual-lang mn-bilingual-lang-en" lang="en"')
    end

    it "emits the zh/en/both toggle and starts in both mode" do
      expect(html).to include('<button type="button" data-view="both"')
      expect(html).to include('<button type="button" data-view="zh"')
      expect(html).to include('<button type="button" data-view="en"')
      expect(html).to include('<body class="mn-bilingual-view-both">')
      expect(html).to include('<style id="mn-bilingual-style">')
      expect(html).to include('<script id="mn-bilingual-script">')
    end

    it "shares the single-language reader chrome" do
      expect(html).to include('id="settings-toggle"')
      expect(html).to include('id="toc-sidebar"')
      expect(html).to include('<style id="reader-style">')
      expect(html).to include("window.MN_LABELS")
    end

    it "moves the zh section id onto the pair wrapper" do
      expect(html).to include('<div class="mn-bilingual-pair" id="z1">')
      expect(html).to include('<div class="mn-bilingual-pair" id="zhcover">')
      expect(html).not_to include('<div id="z1">')
    end

    it "prefixes the English ids and in-document links" do
      expect(html).to include('id="en-e1"')
      expect(html).not_to include(' id="e1"')
      expect(html).to include('href="#en-e2"')
    end

    it "adds the English TOC to the sidebar and follows the language" do
      expect(html).to include('class="toc-list mn-bilingual-toc-zh"')
      expect(html).to include('class="toc-list mn-bilingual-toc-en"')
      expect(html).to include('href="#en-ec1"')
      expect(html).to include('data-target="en-ec1"')
      expect(html).to include('href="#zc1"')
    end

    it "deep-links the language view through the ?view= parameter" do
      expect(html).to include('data-view-param="view"')
      expect(html).to include("urlView && allowed(urlView) ? urlView :")
      expect(html).to include("window.history.replaceState")
      expect(html).to include("url.searchParams.set(PARAM, view)")
    end

    it "keys the bar labels for the document i18n table" do
      expect(html).to include('data-mn-label="bilingual_bar_title"')
      expect(html).to include('data-mn-label="bilingual_view_both"')
      expect(html).to include('data-mn-label-title="bilingual_view_en_title"')
      expect(html).to include('data-mn-label-aria="bilingual_bar_aria"')
      expect(html).to include('data-mn-label="bilingual_colhead_zh"')
      expect(html).to include("window.MN_LABELS")
      expect(html).to include("function applyLabels()")
    end
  end

  describe "the bilingual bar labels" do
    it "defaults to the bilingual strings when no labels are given" do
      zh, en = aligned_pair
      html = described_class.merge(zh, en)
      expect(html).to include('data-mn-label="bilingual_bar_title">双语对照</span>')
      expect(html).to include('data-mn-label="bilingual_view_both">对照</button>')
      expect(html).to include('data-mn-label="bilingual_colhead_en">English</span>')
    end

    it "substitutes the labels passed explicitly" do
      zh, en = aligned_pair
      html = described_class.merge(zh, en, labels: {
        "bilingual_bar_title" => "雙語對照",
        "bilingual_view_both" => "並排",
        "bilingual_view_both_title" => "Side by side (1)",
        "bilingual_bar_aria" => "語言檢視",
        "bilingual_colhead_zh" => "中文",
      })
      expect(html).to include('data-mn-label="bilingual_bar_title">雙語對照</span>')
      expect(html).to include('data-mn-label="bilingual_view_both">並排</button>')
      expect(html).to include('title="Side by side (1)"')
      expect(html).to include('aria-label="語言檢視"')
      expect(html).to include('data-mn-label="bilingual_colhead_zh">中文</span>')
    end

    it "reads the labels from the zh page's document i18n labels" do
      zh, en = aligned_pair
      zh = zh.sub('window.MN_LABELS = {"search_document":"Search"}',
                  'window.MN_LABELS = {"bilingual_view_zh":"汉语","bilingual_bar_title":"双语文"}')
      html = described_class.merge(zh, en)
      expect(html).to include('data-mn-label="bilingual_view_zh">汉语</button>')
      expect(html).to include('data-mn-label="bilingual_bar_title">双语文</span>')
    end

    it "uses the labels on the solo row tag" do
      zh, en = aligned_pair(extra_zh: section("zextra", "附：补充内容"))
      zh = zh.sub('window.MN_LABELS = {"search_document":"Search"}',
                  'window.MN_LABELS = {"bilingual_solo_zh":"仅中文"}')
      html = described_class.merge(zh, en)
      expect(html).to include('data-mn-label="bilingual_solo_zh">仅中文</div>')
    end

    it "exposes every bar label key in the document chrome labels" do
      require "metanorma/html"
      keys = Metanorma::Html::BaseRenderer::CHROME_I18N_KEYS.keys
      expect(keys).to include(*described_class::Chrome::LABELS.keys)
    end
  end

  describe "alternate language links" do
    it "emits the pair's alternates from merge_files when the head carries none" do
      Dir.mktmpdir do |dir|
        zh_path = File.join(dir, "doc-zh.html")
        en_path = File.join(dir, "doc-en.html")
        zh, en = aligned_pair
        File.write(zh_path, zh)
        File.write(en_path, en)
        html = described_class.merge_files(zh_path, en_path)
        expect(html).to include('<link rel="alternate" hreflang="zh" href="doc-zh.html">')
        expect(html).to include('<link rel="alternate" hreflang="en" href="doc-en.html">')
      end
    end

    it "keeps the head alternates the zh page already carries" do
      zh, en = aligned_pair
      links = '<link rel="alternate" hreflang="zh" href="/abs/doc-zh.html">' \
              '<link rel="alternate" hreflang="en" href="/abs/doc-en.html">'
      zh = zh.sub("</head>", "#{links}</head>")
      html = described_class.merge(zh, en,
                                   alternates: [{ lang: "zh", href: "doc-zh.html" },
                                                { lang: "en", href: "doc-en.html" }])
      expect(html).to include('href="/abs/doc-zh.html"')
      expect(html).to include('href="/abs/doc-en.html"')
      expect(html.scan('hreflang="zh"').size).to eq(1)
      expect(html.scan('hreflang="en"').size).to eq(1)
    end

    it "adds only the missing language when one alternate is already listed" do
      zh, en = aligned_pair
      zh = zh.sub("</head>", '<link rel="alternate" hreflang="zh" href="/abs/doc-zh.html"></head>')
      html = described_class.merge(zh, en,
                                   alternates: [{ lang: "zh", href: "doc-zh.html" },
                                                { lang: "en", href: "doc-en.html" }])
      expect(html).to include('<link rel="alternate" hreflang="en" href="doc-en.html">')
      expect(html).not_to include('hreflang="zh" href="doc-zh.html"')
    end
  end

  describe "a pair with an unpaired zh section" do
    let(:merger) do
      zh, en = aligned_pair(
        extra_zh: section("zextra", "附：补充内容"),
      )
      merger_class.new(zh, en)
    end
    let(:html) { merger.merge }

    before { html }

    it "emits a solo row for the unpaired section" do
      expect(merger.mode).to eq("pair")
      expect(merger.zh_only).to eq(1)
      expect(html).to include("mn-bilingual-pair mn-bilingual-pair-solo " \
                              "mn-bilingual-solo-zh")
      expect(html).to include('<div class="mn-bilingual-solo-tag" ' \
                              'data-mn-label="bilingual_solo_zh">中文 only</div>')
    end
  end

  describe "a pair whose structures differ" do
    let(:merger) do
      zh = page(
        lang: "zh",
        sections: numbered("zh", 3),
        toc: [["zc1", "1 第一条"]],
      )
      en = page(
        lang: "en",
        sections: section("e1", "1 Other") +
          section("e8", "8 Other") +
          section("e9", "9 Other"),
        toc: [["ec1", "1 Other"]],
      )
      merger_class.new(zh, en)
    end
    let(:html) { merger.merge }

    before { html }

    it "falls back to the whole-document language toggle" do
      expect(merger.mode).to eq("toggle")
      expect(html).to include('data-mode="toggle"')
      expect(html).not_to include('<button type="button" data-view="both"')
      expect(html).to include('<body class="mn-bilingual-view-zh">')
      expect(html).to include('data-mn-bilingual-lang="zh"')
      expect(html).to include('data-mn-bilingual-lang="en"')
      expect(html).to include('id="en-e1"')
    end
  end

  describe "a pair sharing a Metanorma section id" do
    let(:merger) do
      zh = page(lang: "zh", sections: numbered("zh", 2) +
                section("shared-scope", "1 范围"))
      en = page(lang: "en", sections: numbered("en", 2) +
                section("shared-scope", "9 Something"))
      merger_class.new(zh, en)
    end

    it "pairs the shared ids" do
      merger.merge
      expect(merger.pairs).to eq(3)
      expect(merger.mode).to eq("pair")
    end
  end

  describe "the library entry points" do
    it "merges a pair and writes the output file" do
      Dir.mktmpdir do |dir|
        zh_path = File.join(dir, "doc-zh.html")
        en_path = File.join(dir, "doc-en.html")
        out = File.join(dir, "doc-bilingual.html")
        zh, en = aligned_pair
        File.write(zh_path, zh)
        File.write(en_path, en)

        html = described_class.merge_files(zh_path, en_path, output: out)

        expect(html).to include("mn-bilingual-bar")
        expect(File.read(out)).to eq(html)
      end
    end

    it "derives the output path from the zh file name" do
      expect(described_class.default_output_path("x/doc-zh.html"))
        .to eq("x/doc-bilingual.html")
      expect(described_class.default_output_path("x/doc.html"))
        .to eq("x/doc-bilingual.html")
    end
  end

  describe "the `merge-bilingual` CLI command" do
    it "writes the merged bilingual page to -o" do
      Dir.mktmpdir do |dir|
        zh_path = File.join(dir, "doc-zh.html")
        en_path = File.join(dir, "doc-en.html")
        out = File.join(dir, "out.html")
        zh, en = aligned_pair
        File.write(zh_path, zh)
        File.write(en_path, en)

        Metanorma::Document::CLI.run(
          ["merge-bilingual", zh_path, en_path, "-o", out],
        )

        expect(File.read(out)).to include("mn-bilingual-bar")
        expect(File.read(out)).to include("mn-bilingual-pair")
        expect(File.read(out))
          .to include('<link rel="alternate" hreflang="en" href="doc-en.html">')
      end
    end

    it "defaults the output path to the zh file's -bilingual.html sibling" do
      Dir.mktmpdir do |dir|
        zh_path = File.join(dir, "doc-zh.html")
        en_path = File.join(dir, "doc-en.html")
        zh, en = aligned_pair
        File.write(zh_path, zh)
        File.write(en_path, en)

        Metanorma::Document::CLI.run(["merge-bilingual", zh_path, en_path])

        expect(File.exist?(File.join(dir, "doc-bilingual.html"))).to be(true)
      end
    end

    it "requires both HTML paths" do
      expect do
        Metanorma::Document::CLI.parse_merge_bilingual_options([])
      end.to raise_error(Metanorma::Document::CLI::Error,
                         /zh HTML path required/)
      expect do
        Metanorma::Document::CLI.parse_merge_bilingual_options(%w[a.html])
      end.to raise_error(Metanorma::Document::CLI::Error,
                         /en HTML path required/)
    end

    it "rejects a missing input file" do
      expect do
        Metanorma::Document::CLI.parse_merge_bilingual_options(
          %w[missing-zh.html missing-en.html],
        )
      end.to raise_error(Metanorma::Document::CLI::Error, /File not found/)
    end
  end
end
