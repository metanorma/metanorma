require "spec_helper"
require "fileutils"
require_relative "support/helpers"

RSpec.describe Metanorma::Utils do
  it "normalises anchors" do
    expect(Metanorma::Utils.to_ncname("/:ab")).to eq "__ab"
    expect(Metanorma::Utils.to_ncname("Löwe")).to eq "Löwe"
  end

  it "namespaces an XPath the same way after its result is changed" do
    Metanorma::Utils.ns("//sections/clause[title]")
    cached = Metanorma::Utils.ns("//sections/clause[title]")
    expect(cached).to eq "//xmlns:sections/xmlns:clause[xmlns:title]"
    cached << "/changed"
    expect(Metanorma::Utils.ns("//sections/clause[title]"))
      .to eq "//xmlns:sections/xmlns:clause[xmlns:title]"
  end

  it "sets metanorma IDs if not provided" do
    uuid = /^_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/
    expect(Metanorma::Utils.anchor_or_uuid)
      .to match (uuid)
    expect(Metanorma::Utils.anchor_or_uuid(UtilsSpecHelpers::Dummy.new(nil)))
      .to match (uuid)
    expect(Metanorma::Utils.anchor_or_uuid(UtilsSpecHelpers::Dummy.new("")))
      .to match (uuid)
    expect(Metanorma::Utils.anchor_or_uuid(UtilsSpecHelpers::Dummy.new("A"))).to eq "A"
  end

  it "generates XML snippets from Asciidoctor" do
    input = <<~INPUT
      <A> &#150;
    INPUT

    doc = (Asciidoctor::Document.new input.lines,
                                     { standalone: false }).parse
    out = Metanorma::Utils.noko do |xml|
      xml << doc.blocks.first.content
    end
    output = <<~OUTPUT
      &lt;A&gt; 
    OUTPUT
    expect(out).to be_xml_equivalent_to output.strip
    out = Metanorma::Utils.noko_html do |xml|
      xml << doc.blocks.first.content
    end
    expect(out.join).to be_xml_equivalent_to output.strip
  end

  it "keeps noko_html fragments independent of the shared template" do
    template_children = Metanorma::Utils.noko_template.children.clone

    first = Metanorma::Utils.noko_html { |xml| xml.p "first" }
    second = Metanorma::Utils.noko_html { |xml| xml.p "second" }

    expect(first.join).to be_xml_equivalent_to "<p>first</p>"
    expect(second.join).to be_xml_equivalent_to "<p>second</p>"
    expect(Metanorma::Utils.noko_template.children.map(&:to_s))
      .to eq(template_children.map(&:to_s))
  end

  it "retires the noko template after NOKO_TEMPLATE_CALLS calls, output unchanged" do
    template = Metanorma::Utils.noko_template

    outputs = Array.new(Metanorma::Utils::NOKO_TEMPLATE_CALLS + 1) do
      Metanorma::Utils.noko { |xml| xml.p "text" }
    end

    expect(outputs.uniq.size).to eq(1)
    expect(Metanorma::Utils.noko_template).not_to equal(template)
  end

  # metanorma/metanorma#748: a Nokogiri document caches every node wrapper
  # built against it for its lifetime, and noko's nodes are garbage once the
  # fragment is serialised — an unretired template retained every noko node
  # of every document compiled in the process.
  it "releases the nodes built against retired templates" do
    require "objspace"

    Thread.new do
      (Metanorma::Utils::NOKO_TEMPLATE_CALLS * 20).times do
        Metanorma::Utils.noko { |xml| xml.p { xml.em "text" } }
      end
    end.join
    GC.start

    retained = ObjectSpace.each_object(Nokogiri::XML::DocumentFragment).count
    expect(retained).to be < Metanorma::Utils::NOKO_TEMPLATE_CALLS * 4
  end

  it "wraps an Asciidoctor node in paragraph" do
    input = <<~INPUT
      NOTE: XYZ
    INPUT
    input2 = <<~INPUT
      ====
      A

      B
      ====
    INPUT

    doc = (Asciidoctor::Document.new input.lines,
                                     { standalone: false }).parse
    doc2 = (Asciidoctor::Document.new input2.lines,
                                      { standalone: false }).parse

    out = Metanorma::Utils.noko do |xml|
      Metanorma::Utils.wrap_in_para(doc.blocks.first, xml)
    end
    expect(out).to be_xml_equivalent_to <<~OUTPUT
      <p>XYZ</p>
    OUTPUT
    out = Metanorma::Utils.noko do |xml|
      Metanorma::Utils.wrap_in_para(doc2.blocks.first, xml)
    end
    expect(out).to be_xml_equivalent_to <<~OUTPUT
      <div class="paragraph"><p>A</p></div><div class="paragraph"><p>B</p></div>
    OUTPUT
  end

  it "deals with eoln in different scripts" do
    input = %w(A <em>B</em> C)
    expect(Metanorma::Utils.line_sanitise(input)).to eq [
      "A ", "<em>B</em> ", "C"
    ]
    input = %w(す <em>る</em> 場)
    expect(Metanorma::Utils.line_sanitise(input)).to eq [
      "す", "<em>る</em>", "場"
    ]
    input = ["す", "<em>る</em>", "場", ""]
    expect(Metanorma::Utils.line_sanitise(input)).to eq [
      "す", "<em>る</em>", "場", ""
    ]
  end

  it "applies namespace to xpath" do
    expect(Metanorma::Utils.ns("//ab/Bb/c1-d[ancestor::c][d = 'x'][e/f]"))
      .to be_xml_equivalent_to("//xmlns:ab/xmlns:Bb/xmlns:c1-d[ancestor::xmlns:c]" \
                           "[xmlns:d = 'x'][xmlns:e/xmlns:f]")
  end

  it "converts HTML escapes to hex" do
    expect(Metanorma::Utils.numeric_escapes("A&eacute;B"))
      .to be_xml_equivalent_to "A&#xe9;B"
    expect(Metanorma::Utils.numeric_escapes("A<X>&eacute;</X>B"))
      .to be_xml_equivalent_to "A<X>&#xe9;</X>B"
  end

  it "case transforms XML snippets" do
    expect(Metanorma::Utils
      .case_transform_xml("Title <span class='abc'>abc</span> title", :upcase))
      .to be_xml_equivalent_to 'TITLE <span class="abc">ABC</span> TITLE'
  end

  it "detects GUID anchors" do
    expect(Metanorma::Utils
      .guid_anchor?("_78e83945-77cf-4330-b804-19ba4f387f51"))
      .to eq true
    expect(Metanorma::Utils
      .guid_anchor?("_78e83945-77cf-4330-b804-19ba4f387f512"))
      .to eq false
  end

  it "generates content hash" do
    input = <<~INPUT
      <metanorma>
      <a>
        <b>C</b>
      </a>
      <a>C</a>
      </metanorma>
    INPUT
    xml = Nokogiri::XML(input)
    expect(Metanorma::Utils.contenthash(xml.at("//a[1]")))
      .to be_xml_equivalent_to "_acf23073-0e6b-9e99-5285-032c2dd00d0c"
    expect(Metanorma::Utils.contenthash(xml.at("//a[2]")))
      .to be_xml_equivalent_to "_49246c6e-cf2b-9326-e13f-e6d0cf905178"
  end

  describe ".contenthash" do
    [nil, "https://www.metanorma.org/ns/iec"].each do |namespace|
      context "with namespace #{namespace.inspect}" do
        let(:xml) do
          Nokogiri::XML(<<~XML)
            <metanorma xmlns="#{namespace}">
              <bibliography><references normative="true">
                <title>Normative references</title>
                <bibitem>
                  <title>Rice <em>specification</em></title>
                  <docidentifier>ISO 7301</docidentifier>
                  <date type="published"><on>2026-12-09</on></date>
                  <fetched>2026-12-09</fetched>
                </bibitem>
                <bibitem>
                  <title>Test methods</title>
                  <fetched>2026-12-09</fetched>
                </bibitem>
              </references></bibliography>
            </metanorma>
          XML
        end
        let(:ancestors) do
          xml.xpath("//*[local-name()='fetched']/ancestor::*")
        end

        it "preserves ancestor IDs when only retrieval dates change" do
          ids = ancestors.map { |node| Metanorma::Utils.contenthash(node) }
          xml.xpath("//*[local-name()='fetched']").each do |node|
            node.content = "2026-12-08"
          end

          expect(ancestors.map { |node| Metanorma::Utils.contenthash(node) })
            .to eq(ids)
        end

        it "does not modify the source XML" do
          original = xml.to_xml
          ancestors.each { |node| Metanorma::Utils.contenthash(node) }

          expect(xml.to_xml).to eq(original)
        end

        %w(title date).each do |name|
          it "changes ancestor IDs when the bibliography #{name} changes" do
            references = xml.at("//*[local-name()='references']")
            original = Metanorma::Utils.contenthash(references)
            xml.at("//*[local-name()='bibitem']/*[local-name()='#{name}']")
              .content = "Changed content"

            expect(Metanorma::Utils.contenthash(references)).not_to eq(original)
          end
        end
      end
    end
  end

  it "uses add_first_child" do
    input = <<~INPUT
      <metanorma>
      <a/>
      <b>C</b>
      <c><d/></c>
      </metanorma>
    INPUT
    xml = Nokogiri::XML(input)
    xml.at("//a").add_first_child("<x>A</x>")
    xml.at("//b").add_first_child("<x>B</x>")
    xml.at("//c").add_first_child("<x>C</x>")
    expect(xml.root.to_xml)
      .to be_xml_equivalent_to <<~OUTPUT
        <metanorma>
        <a><x>A</x></a>
        <b><x>B</x>C</b>
        <c><x>C</x><d/></c>
        </metanorma>
      OUTPUT
  end
end
