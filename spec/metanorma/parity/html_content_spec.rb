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

  let(:presentation_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc"
                 type="presentation" flavor="standoc">
        <bibdata type="standard">
          <title language="en" type="main">Parity sample</title>
          <language>en</language><script>Latn</script>
        </bibdata>
        <sections>
          <clause id="scope" displayorder="1">
            <fmt-title depth="1">Scope</fmt-title>
            <p id="sample">An authored paragraph for parity.</p>
          </clause>
        </sections>
      </metanorma>
    XML
  end

  def expect_authored_paragraph(xml)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "sample.presentation.xml")
      File.write(path, xml)
      %i[isodoc document].each do |engine|
        html = comparer.send(:render, engine, path, xml, dir)
        paragraphs = Nokogiri::HTML5(html).css("p").map(&:text)
        expect(paragraphs).to include("An authored paragraph for parity."),
                              "#{engine} omitted the authored paragraph"
      end
    end
  end

  it "preserves authored content when rendering with both real engines" do
    expect_authored_paragraph(presentation_xml)
  end

  it "preserves paragraphs directly under sections with both real engines" do
    xml = presentation_xml.sub('<clause id="scope" displayorder="1">', "")
      .sub('<fmt-title depth="1">Scope</fmt-title>', "").sub("</clause>", "")
    expect_authored_paragraph(xml)
  end
end
