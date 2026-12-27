require "spec_helper"

RSpec.describe Metanorma::Standoc::Image do
  let(:harness) { Class.new { include Metanorma::Standoc::Image }.new }
  let(:xmlns) do
    'xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"'
  end
  let(:svg_body) do
    <<~SVG
      <style>.k { fill: url(#g) } .m { stroke: red }</style>
      <defs>
        <linearGradient id="g"/>
        <clipPath id="cp"><rect/></clipPath>
        <filter id="uniq1"/>
      </defs>
      <circle class="k m" fill="url(#g)" clip-path="url(#cp)" filter="url(#uniq1)"/>
      <use xlink:href="#g"/>
      <use href="#cp"/>
      <use xlink:href="#uniq1"/>
      <a href="http://example.com/#g"/>
    SVG
  end
  let(:host) do
    <<~XML
      <root xmlns:xlink="http://www.w3.org/1999/xlink">
        <p id="g">host text</p>
        <svg #{xmlns} id="s1">#{svg_body}</svg>
        <svg #{xmlns} id="mid"><defs><rect id="solo"/></defs><use href="#solo"/></svg>
        <svg #{xmlns} id="s3">#{svg_body.gsub('uniq1', 'uniq3')}</svg>
        <p id="tail">tail text</p>
      </root>
    XML
  end
  let(:expected) do
    <<~XML
      <root xmlns:xlink="http://www.w3.org/1999/xlink">
        <p id="g">host text</p>
        <svg #{xmlns} id="s1">
          <style>.k_inject_0 { fill: url(#g_inject_0) } .m_inject_0 { stroke: red }</style>
          <defs>
            <linearGradient id="g_inject_0"/>
            <clipPath id="cp_inject_0"><rect/></clipPath>
            <filter id="uniq1"/>
          </defs>
          <circle class="k_inject_0 m_inject_0" fill="url(#g_inject_0)" clip-path="url(#cp_inject_0)" filter="url(#uniq1)"/>
          <use xlink:href="#g_inject_0"/>
          <use href="#cp_inject_0"/>
          <use xlink:href="#uniq1"/>
          <a href="http://example.com/#g"/>
        </svg>
        <svg #{xmlns} id="mid"><defs><rect id="solo"/></defs><use href="#solo"/></svg>
        <svg #{xmlns} id="s3">
          <style>.k_inject_1 { fill: url(#g_inject_2) } .m_inject_1 { stroke: red }</style>
          <defs>
            <linearGradient id="g_inject_2"/>
            <clipPath id="cp_inject_2"><rect/></clipPath>
            <filter id="uniq3"/>
          </defs>
          <circle class="k_inject_1 m_inject_1" fill="url(#g_inject_2)" clip-path="url(#cp_inject_2)" filter="url(#uniq3)"/>
          <use xlink:href="#g_inject_2"/>
          <use href="#cp_inject_2"/>
          <use xlink:href="#uniq3"/>
          <a href="http://example.com/#g"/>
        </svg>
        <p id="tail">tail text</p>
      </root>
    XML
  end

  {
    "Nokogiri" => ->(xml) { Nokogiri::XML(xml) },
    "Moxml" => ->(xml) { Moxml.new(:leptris).parse(xml) },
  }.each do |family, parser|
    context "with a #{family} document" do
      let(:doc) { parser.call(host) }

      it "disambiguates ids and references in place, preserving the host" do
        harness.svg_cleanup(doc)
        expect(doc.root.to_xml).to be_xml_equivalent_to expected
      end

      it "mutates the original document object" do
        before = doc.root
        harness.svg_cleanup(doc)
        # read back through the root held from before the cleanup: it shows the
        # change only if the tree was mutated in place. Not `equal before`:
        # Moxml may hand out a new wrapper of the same node, and RSpec then
        # spends many minutes printing both documents.
        [before, doc].each do |xml|
          expect(xml.xpath("//m:svg[@id='s3']//m:linearGradient/@id",
                           "m" => "http://www.w3.org/2000/svg").first.text)
            .to eq "g_inject_2"
        end
        expect(doc.xpath("//p").map { |p| p["id"] }).to eq %w(g tail)
      end

      it "delegates each SVG to Vectory with its suffix and the shared map" do
        allow(Vectory::SvgIdDisambiguator).to receive(:rewrite)
          .and_call_original
        harness.svg_cleanup(doc)
        expect(Vectory::SvgIdDisambiguator).to have_received(:rewrite)
          .with(a_string_including('id="s1"'), "_inject_0",
                a_hash_including("g" => 2, "cp" => 2))
        expect(Vectory::SvgIdDisambiguator).to have_received(:rewrite)
          .with(a_string_including('id="mid"'), "_inject_1",
                a_hash_including("g" => 2, "g_inject_0" => true,
                                 "uniq1" => true))
        expect(Vectory::SvgIdDisambiguator).to have_received(:rewrite)
          .with(a_string_including('id="s3"'), "_inject_2",
                a_hash_including("g" => 2, "cp_inject_0" => true,
                                 "solo" => true))
      end

      it "disambiguates an SVG nested in a colliding SVG" do
        nested = <<~XML
          <root>
            <svg #{xmlns} id="outer"><g id="dupe"/><svg id="inner"><g id="dupe"/><use href="#dupe"/></svg></svg>
            <svg #{xmlns} id="sibling"><g id="dupe"/></svg>
          </root>
        XML
        d = parser.call(nested)
        harness.svg_cleanup(d)
        ids = d.xpath("//m:g/@id", "m" => "http://www.w3.org/2000/svg")
          .map(&:text)
        expect(ids).to eq %w(dupe_inject_0 dupe_inject_0_inject_1
                             dupe_inject_2)
        expect(d.xpath("//m:use/@href", "m" => "http://www.w3.org/2000/svg")
          .map(&:text)).to eq ["#dupe_inject_0_inject_1"]
      end

      it "leaves documents without SVGs, or SVGs without ids, untouched" do
        xml = "<root><p id='a'>x</p><svg xmlns='http://www.w3.org/2000/svg'>" \
              "<circle/></svg></root>"
        d = parser.call(xml)
        harness.svg_cleanup(d)
        expect(d.root.to_xml).to be_xml_equivalent_to xml
      end
    end
  end

  context "with a repeated SVG root id in a Nokogiri document" do
    let(:xml) do
      <<~XML
        <root>
          <svg #{xmlns} id="Layer_1"><g id="a"/></svg>
          <svg #{xmlns} id="Layer_1"><g id="b"/></svg>
          <svg #{xmlns} id="Layer_1_inject_1"><g id="c"/></svg>
        </root>
      XML
    end

    it "keeps the first root id and suffixes later ones by position" do
      doc = Nokogiri::XML(xml)
      harness.svg_cleanup(doc)
      ids = doc.xpath("//m:svg/@id", "m" => "http://www.w3.org/2000/svg")
        .map(&:text)
      expect(ids).to eq %w(Layer_1 Layer_1_inject_1 Layer_1_inject_1_inject_2)
    end
  end
  describe "#read_in_if_svg?" do
    let(:svg_with_decl) do
      <<~SVG
        <?xml version="1.0" encoding="utf-8"?>
        <!-- Generator: test -->
        <svg #{xmlns} id="Layer_1"><rect id="r"/></svg>
      SVG
    end
    let(:svg_path) { File.join(Dir.tmpdir, "read_in_if_svg_decl_#{Process.pid}.svg") }

    before { File.write(svg_path, svg_with_decl) }

    after { File.delete(svg_path) }

    it "embeds the root element without the file's XML declaration" do
      doc = Nokogiri::XML(format('<root><image src="%s" id="i"/></root>',
                                  File.basename(svg_path)))
      img = doc.at_xpath("//image")
      embedded = harness.read_in_if_svg?(img, Dir.tmpdir + "/")
      expect(embedded).to be true
      out = doc.root.to_xml
      expect(out).to include("<svg")
      expect(out).to include("<rect")
      expect(out).not_to include("<?xml")
    end

    it "does not embed the SVG again when the image already carries it" do
      doc = Moxml.parse(format('<root><image src="%s" id="i"/></root>',
                               File.basename(svg_path)))
      img = doc.at_xpath("//image")
      harness.read_in_if_svg?(img, Dir.tmpdir + "/")
      harness.read_in_if_svg?(img, Dir.tmpdir + "/")
      svgs = doc.xpath("//m:svg", "m" => "http://www.w3.org/2000/svg")
      expect(svgs.length).to eq(1)
    end
  end
end
