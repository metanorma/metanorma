require "spec_helper"

# Keep the feature-specific filename required for this regression spec.
RSpec.describe Metanorma::Standoc do # rubocop:disable RSpec/SpecFilePathFormat
  let(:input) do
    <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      .lang:zh[示意图] lang:en[Schematic diagram]
      image::example.png[]

      .lang:zh[示意图] lang:en[Schematic diagram]
      |===
      |A |B
      |===

      NOTE: lang:zh[示意图] lang:en[Schematic diagram]
    INPUT
  end
  let(:doc) { Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS)) }
  let(:captions) do
    doc.xpath("//xmlns:figure/xmlns:name | //xmlns:table/xmlns:name")
  end

  %w[figure/name table/name note/p].each do |path|
    it "splits #{path} into Chinese and English", :aggregate_failures do
      nodes = doc.xpath("//xmlns:#{path.gsub('/', '/xmlns:')}")
      expect(nodes.map { |node| node["language"] }).to eq(%w[zh en])
      expect(nodes.map(&:text)).to eq(["示意图", "Schematic diagram"])
    end
  end

  it "assigns distinct IDs to all figure and table names",
     :aggregate_failures do
    ids = captions.map { |node| node["id"] }
    expect(ids).to all(be_a(String).and(matching(/\S/)))
    expect(ids.uniq.size).to eq(4)
  end

  context "in a clause, resolved for presentation" do
    let(:input) do
      <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :novalid:
        :no-isobib:
        :data-uri-image: false
        :docnumber: 1000
        :copyright-year: 2026
        :publisher: Ribose
        :language: zh

        == Scope

        .lang:zh[示意图] lang:en[Schematic diagram]
        image::example.png[]

        .lang:zh[数据] lang:en[Data]
        |===
        |A |B
        |===

        NOTE: lang:zh[注] lang:en[Note]
      INPUT
    end

    let(:semantic) { Asciidoctor.convert(input, *OPTIONS) }
    let(:schema) do
      path = "../../lib/metanorma/validate/standoc-compile.rng"
      Leptris::XML::RelaxNG.parse_file(File.expand_path(path, __dir__))
    end
    let(:presentation) do
      IsoDoc::PresentationXMLConvert.new({})
        .convert("test", semantic, true)
    end
    let(:doc) { Nokogiri::XML(presentation).remove_namespaces! }

    it "validates against the grammar" do
      expect(schema.validate_errors(Leptris::XML.parse(semantic, readonly: true)))
        .to be_empty
    end

    it "resolves the figure and table captions into language-tagged fmt-names" do
      %w(figure table).each do |tag|
        block = doc.at("//#{tag}")
        expect(block.xpath("./fmt-name").map { |n| n["language"] })
          .to eq(%w(zh en))
      end
      expect(doc.at("//figure/fmt-name").text).to start_with("图1")
      expect(doc.at("//figure/fmt-name").text).to include("示意图")
      expect(doc.at("//table/fmt-name").text).to start_with("表1")
      expect(doc.at("//table/fmt-name").text).to include("数据")
    end

    it "labels the note in both languages" do
      expect(doc.xpath("//note/fmt-name").map { |n| n["language"] })
        .to eq(%w(zh en))
    end
  end
end
