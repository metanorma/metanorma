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
      footnotes: [[[nil, "First note"]], []],
      xrefs: [[["Figure 1", ["figure", 1]]], []],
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

  context "with generated furniture" do
    let(:generated) do
      <<~HTML
        <div class="title-section"><p>Published XXX</p></div>
        <div class="TOC" id="contents"><h1>Contents</h1></div>
        <p class="zzSTDTitle1">Title</p>
      HTML
    end
    let(:replacement) do
      <<~HTML
        <h2 class="toc-heading">Contents</h2>
        <div id="contents"><h1>Contents</h1></div>
        <p class="doc-title">Title</p><div><p>Title</p></div>
      HTML
    end

    def authored
      '<h2 id="clause">Contents</h2><p>Published XXX</p><p>Title</p>'
    end

    it "ignores generated furniture by structure" do
      expect(comparer.differences(generated + authored, replacement + authored))
        .to be_empty
    end

    it "preserves authored content with the same text as generated furniture" do
      expect(comparer.differences(generated + authored, replacement).keys)
        .to contain_exactly(:headings, :paragraphs)
    end
  end

  context "with resolved cross-references" do
    let(:links) do
      '<a href="#one">See clause</a><div id="one"><h2>1 Scope</h2></div>' \
        '<div id="two"><h2>2 Requirements</h2></div>'
    end

    it "compares destination headings regardless of fragment IDs" do
      expect(comparer.differences(links, links.gsub("one", "renamed")))
        .to be_empty
    end

    it "detects a changed destination with unchanged link text" do
      expect(comparer.differences(links,
                                  links.sub('href="#one"', 'href="#two"')))
        .to eq(xrefs: [[["See clause", "1 Scope"]],
                       [["See clause", "2 Requirements"]]])
    end

    it "detects changed link text" do
      expect(comparer.differences(links,
                                  links.sub("See clause", "See elsewhere")))
        .to have_key(:xrefs)
    end

    it "does not match a dangling reference to a resolved one" do
      expect(comparer.differences(links,
                                  links.sub('href="#one"', 'href="#missing"')))
        .to have_key(:xrefs)
    end

    it "distinguishes links to otherwise identical figures" do
      figures = '<figure id="a"><img alt="Flow"></figure>' \
                '<figure id="b"><img alt="Flow"></figure>'
      old = %(<a href="#a">Figure</a>#{figures})
      expect(comparer.differences(old, old.sub('href="#a"', 'href="#b"')))
        .to have_key(:xrefs)
    end

    it "matches links to the same table despite different cell markup" do
      old = '<a href="#t">Table 1</a><table id="t"><tr><td>A</td>' \
            "<td>B</td></tr></table>"
      new = '<a href="#t">Table 1</a><table id="t"><tr><td> A </td>' \
            "<td> B </td></tr></table>"
      expect(comparer.differences(old, new)).to be_empty
    end

    it "distinguishes links to different tables" do
      tables = '<table id="a"><tr><td>A</td></tr></table>' \
               '<table id="b"><tr><td>B</td></tr></table>'
      old = %(<a href="#a">Table</a>#{tables})
      expect(comparer.differences(old, old.sub('href="#a"', 'href="#b"')))
        .to have_key(:xrefs)
    end
  end

  context "with table footnotes" do
    let(:old_notes) do
      <<~HTML
        <table><tr><td>cell<a class="TableFootnoteRef" href="#fn:t1">a</a></td></tr>
        <tfoot><tr><td><div id="fn:t1" class="TableFootnote"><p id="p1" class="TableFootnote"><span class="TableFootnoteRef">a</span> Table note.</p></div></td></tr></tfoot></table>
      HTML
    end
    let(:new_notes) do
      <<~HTML
        <table><tr><td>cell<a class="TableFootnoteRef" href="#t-fn-1">a</a></td></tr>
        <tfoot><tr><td><div class="TableFootnote"><div class="TableFootnote" id="t-fn-1"><a class="footnote-backref" href="#t-fnref-1">↩</a><span class="TableFootnoteRef">a</span> Table note.</div></div></td></tr></tfoot></table>
      HTML
    end

    it "resolves a note whose body nests another footnote element" do
      expect(comparer.differences(old_notes, new_notes)).to be_empty
    end

    it "reports changed table footnote content" do
      changed = new_notes.sub("Table note.", "Changed note.")
      expect(comparer.differences(old_notes, changed)).to eq(footnotes: [
        [["a", "Table note."]], [["a", "Changed note."]]
      ])
    end
  end

  context "with footnote references" do
    let(:old_notes) do
      <<~HTML
        <p>Text<a class="FootnoteRef" id="fnref:1" href="#fn:1"><sup>1</sup></a></p>
        <aside class="footnote" id="fn:1"><p><a class="FootnoteRef" href="#fn:1">1</a>First note</p><a href="#fnref:1">Back</a></aside>
        <aside class="footnote" id="fn:2"><p>Second note</p></aside>
      HTML
    end
    let(:new_notes) do
      <<~HTML
        <p>Text<span class="fn-marker"><a class="fn-link" id="fnref-1" href="#footnote-1">1</a><span class="fn-popup">First note</span></span></p>
        <div class="footnote" id="footnote-1"><a class="footnote-backref" href="#fnref-1">Return</a><span class="footnote-label">1</span><p>First note</p></div>
        <div class="footnote" id="footnote-2"><p>Second note</p></div>
      HTML
    end

    it "compares marker text and footnote text despite different markup" do
      expect(comparer.differences(old_notes, new_notes)).to be_empty
    end

    it "reports changed footnote content only under footnotes" do
      changed = new_notes.gsub("First note", "Changed note")
      expect(comparer.differences(old_notes, changed)).to eq(footnotes: [
        [["1", "First note"], [nil, "Second note"]],
        [["1", "Changed note"], [nil, "Second note"]],
      ])
    end

    it "detects a reference redirected to another existing footnote" do
      changed = new_notes.sub('href="#footnote-1"', 'href="#footnote-2"')
      expect(comparer.differences(old_notes, changed).keys).to eq([:footnotes])
    end

    it "detects a dangling footnote reference" do
      changed = new_notes.sub('href="#footnote-1"', 'href="#missing"')
      expect(comparer.differences(old_notes, changed).keys).to eq([:footnotes])
    end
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

    it "leaves the document engine's list of tables to captions" do
      tables = '<ul><li class="toc-list-item toc-tables">' \
               '<a href="#t" class="toc-link">Table 1</a></li></ul>'
      listed = candidate.sub("</nav>", "#{tables}</nav>")
      expect(comparer.differences(reference, listed)).to be_empty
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

  context "with compiled AsciiDoc documents" do
    let(:changed_note_diff) do
      { footnotes: [
        [["1", "First note."], ["2", "Second note."]],
        [["1", "Changed note."], ["2", "Second note."]],
      ] }
    end

    around do |example|
      Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
    end

    def compile_fixture(name)
      xml = Asciidoctor.convert_file(
        fixture_source(name),
        backend: :standoc, safe: :unsafe, to_file: false, header_footer: true,
        attributes: { "nodoc" => "", "novalid" => "", "no-isobib" => "" }
      )
      path = File.expand_path("sample.presentation.xml")
      Metanorma::Core::Isodoc.resolve_converter(:standoc)
        .convert("sample.xml", xml, false, path)
      path
    end

    def fixture_source(name)
      path = File.expand_path("../../fixtures/parity/#{name}", __dir__)
      FileUtils.cp_r(File.dirname(path), "source")
      File.join("source", File.basename(path))
    end

    it "reports parity for the minimal standoc document" do
      expect(comparer.compare(compile_fixture("minimal.adoc"))).to be_empty
    end

    it "reports parity for the complete mn-samples IALA R1025 document" do
      expect(comparer.compare(compile_fixture("r1025/document.adoc")))
        .to be_empty
    end

    def render_fixture(name)
      path = compile_fixture(name)
      xml = File.read(path)
      %i[isodoc document].map do |engine|
        comparer.send(:render, engine, path, xml, Dir.pwd)
      end
    end

    it "reports an authored paragraph changed in real engine output" do
      legacy, document = render_fixture("minimal.adoc")
      changed = document.sub("One paragraph.", "Changed paragraph.")
      expect(comparer.differences(legacy, changed)).to eq(
        paragraphs: [["One paragraph."], ["Changed paragraph."]],
      )
    end

    it "reports parity for real cross-references and footnotes" do
      expect(comparer.differences(*render_fixture("footnotes.adoc")))
        .to be_empty
    end

    it "reports parity for a real cross-reference to a table" do
      expect(comparer.differences(*render_fixture("table_xref.adoc")))
        .to be_empty
    end

    it "reports parity for a real table footnote" do
      expect(comparer.differences(*render_fixture("table_footnote.adoc")))
        .to be_empty
    end

    it "detects changed footnote content in real engine output" do
      legacy, document = render_fixture("footnotes.adoc")
      changed = document.gsub("First note.", "Changed note.")
      expect(comparer.differences(legacy, changed)).to eq(changed_note_diff)
    end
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
