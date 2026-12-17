# frozen_string_literal: true

require "spec_helper"
require "metanorma/parity/html_content"

RSpec.describe Metanorma::Parity::HtmlContent do
  subject(:comparer) { described_class.new(:standoc) }

  let(:reference) do
    <<~HTML
      <nav id="toc"><a href="#scope">1 Scope</a></nav>
      <h2 id="scope"><a class="header" href="#scope">1 Scope</a></h2>
      <p id="old">See <a href="#diagram">Figure 1</a>.</p>
      <table><caption>Table 1</caption><tr><td>Data</td></tr></table>
      <div class="figure" id="diagram"><img alt="Flow">
        <p class="FigureTitle">Figure 1 — Process</p>
      </div>
      <div class="footnote"><p>First note</p></div>
    HTML
  end

  let(:candidate) do
    <<~HTML
      <nav class="toc-nav"><a href="#scope">1 Scope</a></nav>
      <h2 id="scope"><span>1</span>&nbsp;Scope</h2>
      <p id="new" style="color:red">See <a href="#diagram">Figure 1</a>.</p>
      <div class="table-caption">Table 1</div>
      <table><tr><td><p>Data</p></td></tr></table>
      <figure id="diagram"><img alt="Flow">
        <figcaption>Figure 1 — Process</figcaption>
      </figure>
      <aside role="doc-footnote">First note</aside>
      <style>p { color: blue }</style><script>log("debug")</script>
    HTML
  end

  let(:removed_content) do
    {
      headings: [["1 Scope"], []],
      toc: [["1 Scope"], []],
      paragraphs: [["See Figure 1."], []],
      tables: [[[["Data"]]], []],
      figures: [[["", ["Flow"]]], []],
      captions: [["Table 1", "Figure 1 — Process"], []],
      footnotes: [["First note"], []],
      xrefs: [["#diagram"], []],
    }
  end

  it "reports parity despite markup and styling changes" do
    expect(comparer.differences(reference, candidate)).to be_empty
  end

  it "reports only the dropped caption when the figure remains" do
    missing = candidate.sub("<figcaption>Figure 1 — Process</figcaption>", "")
    expect(comparer.differences(reference, missing)).to eq(
      captions: [["Table 1", "Figure 1 — Process"], ["Table 1"]],
    )
  end

  it "detects lost content in every category" do
    expect(comparer.differences(reference, "<body></body>"))
      .to eq(removed_content)
  end

  context "with a browser-populated legacy TOC" do
    let(:reference) do
      <<~HTML
        <script>function toclevel() { return "h1:not(.noTOC),h2"; }</script>
        <main>
          <div class="TOC" id="contents"><h1>Contents</h1></div>
          <h1 id="scope">1 Scope</h1><p>Minimal</p>
          <h2 id="details">1.1 Details</h2>
          <h3>Deep heading</h3><h1 class="noTOC">Excluded</h1>
        </main>
      HTML
    end

    let(:candidate) do
      <<~HTML
        <div class="title-section"><p>Published XXX</p></div>
        <nav class="toc-nav">
          <a href="#contents">Contents</a>
          <a href="#scope">1 Scope</a><a href="#details">1.1 Details</a>
        </nav>
        <main>
          <div id="contents"><h1>Contents</h1></div>
          <p class="doc-title">Minimal</p>
          <h2 id="scope">1 Scope</h2><p>Minimal</p>
          <h3 id="details">1.1 Details</h3>
          <h4>Deep heading</h4><h2>Excluded</h2>
        </main>
      HTML
    end

    it "normalizes layout and uses the legacy TOC depth and exclusions" do
      expect(comparer.differences(reference, candidate)).to be_empty
    end

    it "still reports a dropped static TOC entry" do
      missing = candidate.sub('<a href="#details">1.1 Details</a>', "")
      expect(comparer.differences(reference, missing)).to eq(
        toc: [["1 Scope", "1.1 Details"], ["1 Scope"]],
      )
    end

    it "does not reconstruct an empty server-rendered TOC" do
      empty_toc = reference.sub("<main>", '<nav id="toc"><ul></ul></nav><main>')
      expect(comparer.differences(empty_toc, candidate)).to eq(
        toc: [[], ["1 Scope", "1.1 Details"]],
      )
    end

    it "still reports a dropped body paragraph matching the document title" do
      missing = candidate.sub("<p>Minimal</p>", "")
      expect(comparer.differences(reference, missing)).to eq(
        paragraphs: [["Minimal"], []],
      )
    end
  end

  def stub_engine(engine, path, xml, html)
    converter = instance_double(IsoDoc::HtmlConvert)
    allow(Metanorma::Core::Isodoc).to receive(:resolve_converter)
      .with(:standoc, presxml: false, html_engine: engine)
      .and_return(converter)
    allow(converter).to receive(:convert)
      .with(path, xml, false, anything) { |*, output| File.write(output, html) }
  end

  def compare_sample
    Dir.mktmpdir do |dir|
      path = File.join(dir, "sample.presentation.xml")
      xml = '<metanorma type="presentation"/>'
      File.write(path, xml)
      stub_engine(:isodoc, path, xml, reference)
      stub_engine(:document, path, xml, candidate.sub("Data", "Changed"))
      comparer.compare(path)
    end
  end

  it "compares both engines on the same presentation XML" do
    expect(compare_sample.keys).to eq([:tables])
  end

  context "with both real engines" do
    let(:paragraph) { "An authored paragraph for parity." }
    let(:paragraph_xml) { %(<p id="sample">#{paragraph}</p>) }

    def clause
      <<~XML
        <clause id="scope" displayorder="1">
          <fmt-title depth="1">Scope</fmt-title>
          #{paragraph_xml}
        </clause>
      XML
    end

    def render_both(sections)
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc"
                   type="presentation" flavor="standoc">
          <bibdata type="standard">
            <title language="en" type="main">Parity sample</title>
            <language>en</language><script>Latn</script>
          </bibdata>
          <sections>#{sections}</sections>
        </metanorma>
      XML
      Dir.mktmpdir do |dir|
        path = File.join(dir, "sample.presentation.xml")
        File.write(path, xml)
        %i[isodoc document].map do |engine|
          comparer.send(:render, engine, path, xml, dir)
        end
      end
    end

    def paragraphs(html)
      Nokogiri::HTML5(html).css("p").map(&:text)
    end

    it "preserves a paragraph inside a clause" do
      render_both(clause).each do |html|
        expect(paragraphs(html)).to include(paragraph)
      end
    end

    it "reports the known legacy gap for paragraphs directly under sections",
       :aggregate_failures do
      legacy, document = render_both(paragraph_xml)
      expect(paragraphs(document)).to include(paragraph)

      old, new = comparer.differences(legacy, document).fetch(:paragraphs)
      expect(old).not_to include(paragraph)
      expect(new).to include(paragraph)
    end
  end
end
