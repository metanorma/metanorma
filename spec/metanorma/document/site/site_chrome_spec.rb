# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "json"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

# Site configuration: the theme, top bar, left navigation, right-hand "on
# this page" rail and front page (hero + sponsors) expressed as data.
RSpec.describe Metanorma::Document::Site::CollectionLoader do
  let(:root) { Dir.mktmpdir("site-config") }
  let(:out) { Dir.mktmpdir("site-config-out") }
  let(:site_yaml) do
    <<~YAML
      title: PDF Association Test Site
      description: Publications for testing
      theme: pdfa
      brand:
        name: PDF Association
        href: index.html
      nav:
        - label: Home
          href: index.html
      hero:
        eyebrow: PDF Association
        title: PDF Association publications
        subtitle: Specifications, application notes and best practice guides.
      sponsors:
        - name: Adobe
          url: https://www.adobe.com
        - name: Apryse
      documents_heading: Documents
      footer_text: PDF Association
    YAML
  end

  after do
    FileUtils.remove_entry(root)
    FileUtils.remove_entry(out)
  end

  def member(dir, body)
    path = File.join(root, "documents", dir, "document.presentation.xml")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, <<~XML)
      <?xml version="1.0"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata><title>Member #{dir}</title></bibdata>
        #{body}
      </metanorma>
    XML
  end

  def build(options = {})
    described_class.build(
      Metanorma::Document::CLI::ToSiteOptions.new(input: root, output: out, **options),
    )
  end

  def page(path)
    Nokogiri::HTML(File.read(File.join(out, path)))
  end

  before do
    member("part-1", <<~XML)
      <sections>
        <clause id="a"><title>One</title><p>Body text.</p></clause>
        <clause id="b"><title>Two</title><p>More text.</p></clause>
      </sections>
    XML
  end

  it "renders the themed front page from the site configuration" do
    File.write(File.join(root, "site.yaml"), site_yaml)
    report = build
    expect(report.failed?).to be(false)

    index = page("index.html")
    expect(index.at_css("title").text).to eq("PDF Association Test Site")
    expect(index.at_css(".site-topbar .site-brand-name").text).to eq("PDF Association")
    expect(index.css(".site-topnav a").map { |a| [a.text, a["href"]] })
      .to eq([["Home", "index.html"]])
    expect(index.at_css(".site-hero-title").text).to eq("PDF Association publications")
    expect(index.css(".site-sponsor-list li").map { |li| li.text.strip })
      .to eq(["Adobe", "Apryse"])
    expect(index.at_css(".site-sponsor-list a")["href"]).to eq("https://www.adobe.com")
    expect(index.css(".site-documents a").map { |a| a["href"] })
      .to include("part-1/index.html")
    expect(index.at_css("style").text).to include("--mn-primary: #3a6e85")
    expect(index.to_html).to include("Source+Sans+3")
  end

  it "puts the site chrome and theme on every page" do
    File.write(File.join(root, "site.yaml"), site_yaml)
    build

    clause = page("part-1/clauses/1.html")
    expect(clause.at_css(".site-topbar .site-brand")["href"]).to eq("../../index.html")
    expect(clause.at_css(".site-topnav a")["href"]).to eq("../../index.html")
    expect(clause.at_css(".doc-layout.site-layout")).not_to be_nil
    expect(clause.at_css(".toc-sidebar nav.site-nav")).not_to be_nil
    expect(clause.at_css("main#doc-content nav.site-nav")).to be_nil
    expect(clause.at_css(".site-right-rail .site-right-rail-title").text).to eq("On this page")
    expect(clause.css(".site-right-rail a").map { |a| a["href"] })
      .to include("#a")
    expect(clause.at_css("style").text).to include("--mn-primary: #3a6e85")
  end

  it "loads the theme named on the command line over the site config's" do
    File.write(File.join(root, "site.yaml"), site_yaml)
    build(theme: "standoc")
    expect(page("part-1/clauses/1.html").at_css("style").text)
      .not_to include("--mn-primary: #3a6e85")
  end

  it "keeps the plain index and document chrome without a site configuration" do
    build
    index = page("index.html")
    expect(index.at_css(".site-topbar")).to be_nil
    expect(index.at_css("h1").text).to eq("Documents")
    clause = page("part-1/clauses/1.html")
    expect(clause.at_css(".site-topbar")).to be_nil
    expect(clause.at_css("main#doc-content nav.site-nav")).not_to be_nil
  end

  it "accepts --site and --theme on the to-site command line" do
    path = File.join(root, "site.yaml")
    File.write(path, site_yaml)
    options = Metanorma::Document::CLI.parse_to_site_options(
      [root, "-o", out, "--site", path, "--theme", "pdfa"],
    )
    expect(options.site).to eq(path)
    expect(options.theme).to eq("pdfa")
    expect { Metanorma::Document::CLI.parse_to_site_options([root, "-o", out, "--site", "#{path}.absent"]) }
      .to raise_error(Metanorma::Document::CLI::Error, /File not found/)
  end
end
