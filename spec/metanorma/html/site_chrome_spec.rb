# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "nokogiri"
require "metanorma-standoc"
require "metanorma/standoc/document"
require "metanorma/html"

# Publisher site chrome on the standalone document HTML shell: the top bar
# (theme `site_chrome` or the `site_chrome:` Generator option), the
# per-document breadcrumb trail and the sibling-edition alternates
# (hreflang links in the head and an edition switcher).
RSpec.describe "document HTML site chrome" do
  let(:root) do
    Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">Doc</title><language>en</language></bibdata>
        <sections><clause id="c"><title>C</title><p>Text</p></clause></sections>
      </metanorma>
    XML
  end

  let(:site_chrome) do
    {
      brand: { name: "SinoCrypt", href: "https://www.sinocrypt.org/" },
      nav: [
        { label: "Standards", href: "https://www.sinocrypt.org/standards/" },
        { label: "About", href: "https://www.sinocrypt.org/about/" },
      ],
    }
  end

  let(:breadcrumb) do
    [{ label: "Standards", href: "/standards/" },
     { label: "GM/T 0009-2012" }]
  end

  let(:alternates) do
    [{ lang: "zh", href: "gmt-0009-2012-zh.html", label: "中文",
       current: true },
     { lang: "en", href: "gmt-0009-2012-en.html", label: "English" }]
  end

  def render(**options)
    Nokogiri::HTML(
      Metanorma::Html::StandardRenderer.new
        .generate_full_document(root, **options),
    )
  end

  def theme_dir(yaml)
    dir = Dir.mktmpdir("site-chrome-theme")
    File.write(File.join(dir, "theme.yaml"), yaml)
    Metanorma::Html::Theme.from_theme_dir(dir)
  end

  describe "the top bar" do
    it "renders the brand and navigation links from the theme's site_chrome" do
      theme = theme_dir(<<~YAML)
        site_chrome:
          brand:
            name: SinoCrypt
            href: https://www.sinocrypt.org/
            logo: assets/seal.svg
          nav:
            - label: Standards
              href: https://www.sinocrypt.org/standards/
            - label: About
              href: https://www.sinocrypt.org/about/
      YAML
      doc = render(theme: theme)

      expect(doc.at_css(".site-topbar .site-brand")["href"])
        .to eq("https://www.sinocrypt.org/")
      expect(doc.at_css(".site-topbar .site-brand-logo")["src"])
        .to eq("assets/seal.svg")
      expect(doc.at_css(".site-topbar .site-brand-name").text)
        .to eq("SinoCrypt")
      expect(doc.css(".site-topnav a").map { |a| [a.text, a["href"]] })
        .to eq([
          ["Standards", "https://www.sinocrypt.org/standards/"],
          ["About", "https://www.sinocrypt.org/about/"],
        ])
      expect(doc.at_css(".site-topnav")["aria-label"]).to eq("Site")
    end

    it "takes the top bar from the site_chrome Generator option" do
      doc = render(site_chrome: site_chrome)

      expect(doc.at_css(".site-topbar .site-brand-name").text)
        .to eq("SinoCrypt")
      expect(doc.css(".site-topnav a").map(&:text))
        .to eq(["Standards", "About"])
    end

    it "lets the site_chrome option override the theme's record" do
      theme = theme_dir(<<~YAML)
        site_chrome:
          brand:
            name: Theme Brand
            href: /
      YAML
      doc = render(theme: theme, site_chrome: site_chrome)

      expect(doc.at_css(".site-topbar .site-brand-name").text)
        .to eq("SinoCrypt")
      expect(doc.css(".site-topnav a").size).to eq(2)
    end

    it "renders a nav-only bar without a brand anchor" do
      doc = render(site_chrome: { nav: site_chrome[:nav] })
      expect(doc.at_css(".site-topbar .site-brand")).to be_nil
      expect(doc.css(".site-topnav a").size).to eq(2)
    end

    it "renders no top bar without a site_chrome" do
      doc = render
      expect(doc.at_css(".site-topbar")).to be_nil
    end

    it "escapes markup in brand and nav text" do
      doc = render(site_chrome: {
                     brand: { name: "<b>Brand</b>", href: "/x" },
                     nav: [{ label: "<script>x</script>", href: "/y" }],
                   })
      expect(doc.at_css(".site-brand-name").text).to eq("<b>Brand</b>")
      expect(doc.css(".site-topnav script")).to be_empty
      expect(doc.css(".site-topnav a").first.text).to eq("<script>x</script>")
    end
  end

  describe "the breadcrumb" do
    it "renders the trail with the current page unlinked" do
      doc = render(breadcrumb: breadcrumb)

      nav = doc.at_css(".site-chrome-bar nav.site-breadcrumb")
      expect(nav["aria-label"]).to eq("Breadcrumb")
      expect(nav.css("ol li").map(&:text))
        .to eq(["Standards", "GM/T 0009-2012"])
      expect(nav.css("ol li a").map { |a| [a.text, a["href"]] })
        .to eq([["Standards", "/standards/"]])
      expect(nav.at_css("li span[aria-current=page]").text)
        .to eq("GM/T 0009-2012")
    end

    it "renders no breadcrumb bar without a breadcrumb" do
      doc = render(site_chrome: site_chrome)
      expect(doc.at_css(".site-chrome-bar")).to be_nil
      expect(doc.at_css(".site-breadcrumb")).to be_nil
    end
  end

  describe "the sibling editions" do
    it "emits hreflang alternate links in the head" do
      doc = render(alternates: alternates)
      expect(doc.css("head link[rel=alternate]").map do |l|
        [l["hreflang"], l["href"]]
      end)
        .to eq([
          ["zh", "gmt-0009-2012-zh.html"],
          ["en", "gmt-0009-2012-en.html"],
        ])
    end

    it "renders the edition switcher with the current edition marked" do
      doc = render(alternates: alternates)

      nav = doc.at_css(".site-chrome-bar nav.site-editions")
      expect(nav["aria-label"]).to eq("Language editions")
      expect(nav.css("a").map { |a| [a.text, a["hreflang"], a["href"]] })
        .to eq([
          ["中文", "zh", "gmt-0009-2012-zh.html"],
          ["English", "en", "gmt-0009-2012-en.html"],
        ])
      expect(nav.at_css("a[aria-current=page]")["hreflang"]).to eq("zh")
      expect(nav.css("a[aria-current=page]").size).to eq(1)
    end

    it "labels an alternate by its language tag when no label is given" do
      doc = render(alternates: [{ lang: "en", href: "doc-en.html" }])
      expect(doc.at_css(".site-editions a").text).to eq("en")
      expect(doc.at_css(".site-editions a")["aria-current"]).to be_nil
    end

    it "skips entries without a lang or an href" do
      doc = render(alternates: [{ lang: "en", href: "" }, { href: "x.html" }])
      expect(doc.css("head link[rel=alternate]")).to be_empty
      expect(doc.at_css(".site-editions")).to be_nil
      expect(doc.at_css(".site-chrome-bar")).to be_nil
    end
  end

  describe "the chrome bar" do
    it "puts the breadcrumb and the edition switcher in one bar before the header" do
      doc = render(breadcrumb: breadcrumb, alternates: alternates)

      bar = doc.at_css("body > .site-chrome-bar")
      expect(bar).not_to be_nil
      expect(bar.at_css("nav.site-breadcrumb")).not_to be_nil
      expect(bar.at_css("nav.site-editions")).not_to be_nil
      order = doc.at_css("body").element_children.map { |n| n["class"] }
      expect(order.index("site-chrome-bar"))
        .to be < order.index("doc-header")
    end
  end

  describe "Generator options" do
    it "threads site_chrome, breadcrumb and alternates through Generator.generate" do
      html = Metanorma::Html::Generator.generate(
        root, site_chrome: site_chrome, breadcrumb: breadcrumb,
              alternates: alternates
      )
      doc = Nokogiri::HTML(html)

      expect(doc.at_css(".site-topbar .site-brand-name").text).to eq("SinoCrypt")
      expect(doc.css(".site-breadcrumb li").map(&:text))
        .to eq(["Standards", "GM/T 0009-2012"])
      expect(doc.css("head link[rel=alternate]").size).to eq(2)
    end

    it "reaches the renderer through the HTML converter options" do
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
          <bibdata type="standard"><title language="en">Doc</title><language>en</language></bibdata>
          <sections><clause id="c"><fmt-title>C</fmt-title><p>Text</p></clause></sections>
        </metanorma>
      XML
      converter = Metanorma::Core::Isodoc.create(
        :standoc, presxml: false, html_engine: :document,
                  lang: "en", script: "Latn"
      ).configure(site_chrome: site_chrome, breadcrumb: breadcrumb,
                  alternates: alternates)
      doc = Nokogiri::HTML(converter.convert("unused.presentation.xml", xml,
                                             true))

      expect(doc.at_css(".site-topbar .site-brand-name").text).to eq("SinoCrypt")
      expect(doc.css(".site-breadcrumb li").size).to eq(2)
      expect(doc.css("head link[rel=alternate]").size).to eq(2)
    end

    it "rejects a site_chrome that is not a Hash or record" do
      expect { render(site_chrome: "SinoCrypt") }
        .to raise_error(ArgumentError, /site_chrome/)
    end

    it "rejects a breadcrumb entry that is not a Hash" do
      expect { render(breadcrumb: ["Standards"]) }
        .to raise_error(ArgumentError, /Crumb/)
    end
  end

  it "validates the theme's site_chrome record" do
    expect { theme_dir("site_chrome: SinoCrypt\n") }
      .to raise_error(ArgumentError, /Invalid theme value for site_chrome/)
    expect { theme_dir("site_chrome:\n  brand:\n    name: X\n    bogus: 1\n") }
      .to raise_error(ArgumentError, /Invalid theme value for site_chrome/)
  end

  describe "the site-chrome document attribute" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
          <bibdata type="standard"><title language="en">Doc</title><language>en</language></bibdata>
          <sections><clause id="c"><fmt-title>C</fmt-title><p>Text</p></clause></sections>
        </metanorma>
      XML
    end

    it "threads the file's options through Isodoc.create into the HTML" do
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "doc.site-chrome.yaml"), <<~YAML)
          site_chrome:
            brand: { name: SinoCrypt, href: https://www.sinocrypt.org/ }
          breadcrumb:
            - { label: Standards, href: https://www.sinocrypt.org/standards/ }
            - { label: GM/T 0009-2012 }
          alternates:
            - { lang: zh, href: doc-zh.html, label: 中文, current: true }
            - { lang: en, href: doc-en.html, label: EN }
          labels:
            generated_by: "Generated by <strong>SinoCrypt</strong> &mdash; {{ generated_at }}"
        YAML
        node = Asciidoctor.load(
          "= Doc\n:html-site-chrome: doc.site-chrome.yaml\n", safe: :safe
        )
        converter = Metanorma::Core::Isodoc.create(
          :standoc, presxml: false, html_engine: :document,
                    lang: "en", script: "Latn",
                    **Metanorma::Core::HtmlSiteChrome.options(node, dir)
        )
        doc = Nokogiri::HTML(converter.convert("unused.presentation.xml",
                                               xml, true))

        expect(doc.at_css(".site-topbar .site-brand-name").text)
          .to eq("SinoCrypt")
        expect(doc.css(".site-breadcrumb li").map(&:text))
          .to eq(["Standards", "GM/T 0009-2012"])
        expect(doc.css(".site-editions a").map(&:text)).to eq(["中文", "EN"])
        expect(doc.at_css(".doc-footer").text).to include("SinoCrypt")
        expect(doc.at_css(".doc-footer").text).not_to include("Metanorma")
      end
    end
  end
end
