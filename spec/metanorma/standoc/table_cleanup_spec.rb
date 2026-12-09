require "spec_helper"

RSpec.describe Metanorma::Standoc::Table do
  subject(:cleanup) { Object.new.extend(described_class) }

  let(:xml) { Nokogiri::XML(input) }

  def clean_styles(xml)
    cleanup.tr_style_cleanup(xml)
    cleanup.td_style_cleanup(xml)
    xml.to_xml
  end

  context "with 362 styled rows, including header cells" do
    let(:input) do
      rows = (1..362).map do |index|
        "<tr id='row-#{index}' style='old'><th>#{index}" \
          "<tr-style>color: blue</tr-style>" \
          "<td-style>text-align: left</td-style></th><td><p>Value #{index}" \
          "<tr-style>background: white</tr-style>" \
          "<td-style>color: green</td-style><td-style>border: 0</td-style>" \
          "</p></td></tr>"
      end.join
      "<table><tbody>#{rows}</tbody></table>"
    end
    let(:expected) do
      rows = (1..362).map do |index|
        "<tr id='row-#{index}' style='color: blue;background: white'>" \
          "<th style='text-align: left'>#{index}</th>" \
          "<td style='color: green;border: 0'><p>Value #{index}</p></td></tr>"
      end.join
      Nokogiri::XML("<table><tbody>#{rows}</tbody></table>").to_xml
    end

    it "preserves exact XML" do
      expect(clean_styles(xml)).to eq(expected)
    end

    it "is idempotent" do
      clean_styles(xml)
      expect(clean_styles(xml)).to eq(expected)
    end
  end

  context "with nested tables" do
    let(:input) do
      <<~XML
        <table><tbody><tr><td><tr-style>outer-row</tr-style><td-style>outer-cell</td-style><table><tbody><tr><th><tr-style>inner-row</tr-style><td-style>inner-cell</td-style></th></tr></tbody></table><tr-style>last-row</tr-style><td-style>last-cell</td-style></td></tr></tbody></table>
      XML
    end
    let(:expected) do
      <<~XML
        <table><tbody><tr style="outer-row;inner-row;last-row"><td style="outer-cell;inner-cell;last-cell"><table><tbody><tr style="inner-row"><th style="inner-cell"/></tr></tbody></table></td></tr></tbody></table>
      XML
    end

    it "applies styles to every containing row and cell in document order" do
      expect(clean_styles(xml)).to eq(Nokogiri::XML(expected).to_xml)
    end
  end

  context "with orphan markers and unstyled containers" do
    let(:input) do
      <<~XML
        <root><tr-style>orphan</tr-style><td-style>orphan</td-style><table><tbody><tr style="existing"><td style="existing">value</td></tr></tbody></table></root>
      XML
    end
    let(:expected) do
      <<~XML
        <root><table><tbody><tr style="existing"><td style="existing">value</td></tr></tbody></table></root>
      XML
    end

    it "removes orphan markers and preserves existing styles" do
      expect(clean_styles(xml)).to eq(Nokogiri::XML(expected).to_xml)
    end
  end

  context "with 362 unstyled rows" do
    let(:input) do
      "<table><tbody>#{'<tr><td/></tr>' * 362}</tbody></table>"
    end

    before do
      allow(xml).to receive(:xpath).and_call_original
      clean_styles(xml)
    end

    it "uses only two document scans regardless of row count" do
      expect(xml).to have_received(:xpath).twice
    end
  end

  describe "following sources and notes" do
    before do
      allow(xml).to receive(:xpath).and_call_original
      cleanup.sources_table_cleanup(xml)
      cleanup.notes_table_cleanup(xml)
    end

    context "with long source and note chains" do
      let(:sources) do
        (1..362).map { |index| "<source>Source #{index}</source>" }.join
      end
      let(:notes) do
        (1..362).map { |index| "<note>Note #{index}</note>" }.join
      end
      let(:input) do
        separate = notes.gsub("<note>", "<note keep-separate='false'>")
        "<root><table/>#{sources}#{separate}</root>"
      end
      let(:expected) do
        Nokogiri::XML("<root><table>#{sources}#{notes}</table></root>").to_xml
      end

      it "preserves exact XML" do
        expect(xml.to_xml).to eq(expected)
      end

      it "scans the document only once per pass" do
        expect(xml).to have_received(:xpath).twice
      end
    end

    context "with whitespace and comments between siblings" do
      let(:input) do
        <<~XML
          <root><table/> <source>A</source><!--source--> <source>B</source> <note>A</note><!--note--> <note>B</note> <p>Stop</p><note>Separate</note></root>
        XML
      end
      let(:expected) do
        <<~XML
          <root><table><source>A</source><source>B</source><note>A</note><note>B</note></table> <!--source-->  <!--note-->  <p>Stop</p><note>Separate</note></root>
        XML
      end

      it "preserves exact XML and stops at intervening elements" do
        expect(xml.to_xml).to eq(Nokogiri::XML(expected).to_xml)
      end
    end

    context "with separate notes and mixed sources and notes" do
      let(:input) do
        <<~XML
          <root><table/><source>A</source><note keep-separate="false">A</note><note keep-separate="true">Barrier</note><note>Separate</note><table/><note>B</note><source>Separate</source><table/><note keep-separate="TRUE">C</note></root>
        XML
      end
      let(:expected) do
        <<~XML
          <root><table><source>A</source><note>A</note></table><note keep-separate="true">Barrier</note><note>Separate</note><table><note>B</note></table><source>Separate</source><table><note>C</note></table></root>
        XML
      end

      it "stops at separate notes and preserves the source-before-note order" do
        expect(xml.to_xml).to eq(Nokogiri::XML(expected).to_xml)
      end
    end

    context "with namespaced siblings" do
      let(:input) do
        <<~XML
          <root xmlns:x="urn:example"><table/><source>A</source><x:source>Barrier</x:source><source>Separate</source><table/><note>A</note><x:note>Barrier</x:note><note>Separate</note></root>
        XML
      end
      let(:expected) do
        <<~XML
          <root xmlns:x="urn:example"><table><source>A</source></table><x:source>Barrier</x:source><source>Separate</source><table><note>A</note></table><x:note>Barrier</x:note><note>Separate</note></root>
        XML
      end

      it "preserves the namespace filtering of the original XPath" do
        expect(xml.to_xml).to eq(Nokogiri::XML(expected).to_xml)
      end
    end

    context "with tables nested in sources and notes" do
      let(:input) do
        <<~XML
          <root><table/><source><table/><source>Inner source</source><note>Inner note</note></source><note><table/><note>Nested note</note></note></root>
        XML
      end
      let(:expected) do
        <<~XML
          <root><table><source><table><source>Inner source</source><note>Inner note</note></table></source><note><table><note>Nested note</note></table></note></table></root>
        XML
      end

      it "collects nested siblings in the same order" do
        expect(xml.to_xml).to eq(Nokogiri::XML(expected).to_xml)
      end
    end
  end
end
