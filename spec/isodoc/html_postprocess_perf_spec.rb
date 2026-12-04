# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe IsoDoc::HtmlConvert do
  let(:sample_xml) do
    <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata type="standard">
          <title language="en" format="text/plain">Sample Standard</title>
          <docidentifier type="ISO">ISO 99999</docidentifier>
          <language>en</language>
          <script>Latn</script>
          <status><stage>published</stage></status>
          <ext><doctype>standard</doctype></ext>
        </bibdata>
        <sections>
          <clause id="A" displayorder="1">
            <fmt-title>1 Scope</fmt-title>
            <p id="p1">Hello <a id="anchor1"/>world.</p>
          </clause>
        </sections>
      </iso-standard>
    XML
  end

  it "runs to_xhtml and from_xhtml once during postprocess" do
    conv = described_class.new({})
    to_calls = 0
    from_calls = 0
    counter = Module.new do
      define_method(:to_xhtml) do |xml|
        to_calls += 1
        super(xml)
      end

      define_method(:from_xhtml) do |xml|
        from_calls += 1
        super(xml)
      end
    end
    conv.singleton_class.prepend(counter)

    Dir.mktmpdir do |dir|
      out = File.join(dir, "doc.html")
      html = conv.convert(File.join(dir, "doc.xml"), sample_xml, false, out)
      expect(html).to include("Sample Standard")
      expect(to_calls).to eq(1)
      expect(from_calls).to eq(1)
    end
  end

  it "expands non-void self-closing tags in debug mode and direct convert1 calls" do
    conv = described_class.new({})
    html = conv.convert("test", sample_xml, true)
    expect(html).to include("<head></head>")
    expect(html).not_to include("<head/>")
  end

  it "still accepts a String in toHTML for direct callers" do
    conv = described_class.new({})
    conv.convert_init(sample_xml, "test", true)
    Dir.mktmpdir do |dir|
      out = File.join(dir, "direct.html")
      html = conv.toHTML(
        +'<html><head/><body><div class="main-section"><p><a id="x"/>hi</p></div></body></html>',
        out,
      )
      expect(html).to include('<a id="x"></a>hi')
      expect(File.exist?(out)).to be(true)
    end
  end

  it "extracts metadata identically via metadata_only_xml on documents with body sections" do
    conv = described_class.new({})
    docxml, = conv.convert_init(sample_xml, "test", true)
    meta = conv.info(docxml, nil)
    expect(meta[:doctitle]).to eq("Sample Standard")
    expect(meta[:docnumber]).to eq("ISO 99999")
    expect(meta[:doctype]).to eq("Standard")
  end
end
