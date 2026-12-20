# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

# Built pages are checked as a reader's browser would see them, so the
# output HTML (never document XML) is read with Nokogiri here.
RSpec.describe Metanorma::Document::Site::Builder do
  let(:directory) { File.expand_path("../../../fixtures/site", __dir__) }
  let(:input) { File.join(directory, "collection.xml") }
  let(:out) { Dir.mktmpdir("site") }
  let(:options) do
    Metanorma::Document::CLI::ToSiteOptions.new(input: input, output: out)
  end
  let(:report) { Metanorma::Document::Site::CollectionLoader.build(options) }

  after { FileUtils.remove_entry(out) }

  def pages
    Dir.glob("**/*.html", base: out).sort
  end

  def read(path)
    Nokogiri::HTML(File.read(File.join(out, path)))
  end

  def main_text(doc)
    doc.css("main#doc-content").first
  end

  def blocks(doc)
    main_text(doc).css("h1, h2, h3, h4, h5, h6, p, figcaption, td, th, .table-caption")
      .map { |e| e.text.gsub(/\s+/, " ").strip }
      .reject(&:empty?)
  end

  it "numbers each document once, not once per page" do
    allow(Metanorma::Html::Labeller).to receive(:new).and_call_original
    # Counted in this process, so no member is read in another one.
    allow(Metanorma::Document::Site::StreamBuilder).to receive(:fork?).and_return(false)
    options.flavor = "iso"
    report
    expect(pages.size).to be > 2
    expect(Metanorma::Html::Labeller).to have_received(:new).twice
  end

  it "works out the navigation of each document once, not once per page" do
    allow(Metanorma::Html::SitePage::Outline).to receive(:new).and_call_original
    # Counted in this process, so no member is read in another one.
    allow(Metanorma::Document::Site::StreamBuilder).to receive(:fork?).and_return(false)
    report
    expect(pages.size).to be > 2
    expect(Metanorma::Html::SitePage::Outline).to have_received(:new).twice
  end

  it "builds one page per section and per document, plus an index of documents" do
    report
    expect(pages).to include("index.html", "lantern-frame/index.html",
                             "lantern-frame/clauses/2-1-1.html",
                             "lantern-signal/annexes/A.html",
                             "lantern-signal/bibliography.html")
    expect(report.pages).to eq(19)
    expect(pages.size).to eq(19 + 1)
    expect(report.missing_links).to be_empty
    expect(report.missing_assets).to be_empty
    expect(report.links).to eq(cross_document: 3, internal: 2)
  end

  it "has no broken internal link or fragment, and every image is present" do
    report
    pages.each do |page|
      doc = read(page)
      doc.css("a[href]").each do |a|
        href = a["href"]
        next if href.match?(%r{\A(https?:|mailto:)})

        file, fragment = href.split("#", 2)
        target = file.to_s.empty? ? page : File.join(File.dirname(page), file)
        target = Pathname.new(target).cleanpath.to_s
        expect(File).to exist(File.join(out, target)), "#{page}: #{href}"
        next unless fragment

        expect(read(target).at_css("[id='#{fragment}']")).not_to be_nil,
                                                                 "#{page}: #{href}"
      end
      doc.css("img[src]").each do |img|
        next if img["src"].start_with?("data:")

        expect(File).to exist(File.join(out, File.dirname(page), img["src"])),
                        "#{page}: #{img['src']}"
      end
    end
  end

  it "links across documents to the right page and anchor" do
    report
    link = read("lantern-frame/introduction.html").css("a").find { |a| a.text.include?("signal records") }
    expect(link["href"]).to eq("../lantern-signal/clauses/1.html#scope")
    expect(read("lantern-signal/clauses/1.html").at_css("#scope")).not_to be_nil
  end

  it "puts navigation on every section and document page" do
    report
    (pages - ["index.html"]).each do |page|
      nav = read(page).at_css("nav.site-nav")
      expect(nav).not_to be_nil, page
      expect(nav.css("a").size).to be >= 3
    end
    nav = read("lantern-frame/clauses/2.html").at_css("nav.site-nav")
    expect(nav.at_css("a[rel=prev]")["href"]).to eq("1.html")
    expect(nav.at_css("a[rel=next]")["href"]).to eq("2-1.html")
    expect(nav.at_css("a[rel=up]")["href"]).to eq("../index.html")
  end

  it "keeps every block of text of the single-page rendering" do
    report
    %w[lantern-frame lantern-signal].each do |key|
      entry = Metanorma::DocumentCollection::Root.from_xml(File.read(input))
        .entry.entry.find { |e| e.target == key }
      model = Metanorma::Standoc::Document::Root.from_xml(
        File.read(File.join(directory, entry.fileref)),
      )
      single = blocks(Nokogiri::HTML(Metanorma::Html::Generator.generate(model)))
      site = Dir.glob("#{key}/**/*.html", base: out)
        .flat_map { |page| blocks(read(page)) }
      lost = single - site
      expect(lost).to be_empty
      expect(single.size).to be > 8
    end
  end

  it "renders a nested section on its own page and links to it from its parent" do
    report
    parent = blocks(read("lantern-frame/clauses/2-1.html"))
    expect(parent).to include("Join each rail to the next.")
    expect(parent.grep(/Insert a pin/)).to be_empty
    expect(blocks(read("lantern-frame/clauses/2-1-1.html")).grep(/Insert a pin/)).not_to be_empty
    expect(read("lantern-frame/clauses/2-1.html").at_css("p.site-subpage a")["href"])
      .to eq("2-1-1.html")
  end

  it "writes a build report beside the site" do
    report
    expect(JSON.parse(File.read(File.join(out, "site-report.json"))))
      .to include("pages" => 19, "sections_without_id" => 1)
  end

  context "with a link to nowhere" do
    it "writes the text without a link and reports it" do
      collection = Metanorma::DocumentCollection::Root.from_xml(File.read(input))
      documents = collection.entry.entry.to_h do |entry|
        [entry.target, Metanorma::Standoc::Document::Root.from_xml(
          File.read(File.join(directory, entry.fileref)),
        )]
      end
      documents.fetch("lantern-frame").sections.clause.first
        .paragraphs = [Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(
          '<p>See <xref target="nowhere">nothing</xref>.</p>',
        )]
      result = described_class.new(collection, documents: documents,
                                               directories: { "lantern-frame" => directory })
        .build(out)
      expect(result.missing_links).to eq(["lantern-frame: nowhere"])
      page = read("lantern-frame/clauses/1.html")
      expect(page.css("main#doc-content a").map(&:text).join).not_to include("nothing")
      expect(main_text(page).text).to include("nothing")
    end
  end
end
