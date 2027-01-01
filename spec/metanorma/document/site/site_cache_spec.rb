# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"
require "metanorma/document/site/graph"
require "metanorma/document/site/builder"

# rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
# rubocop:disable-next RSpec/DescribeClass
RSpec.describe "site build indexes" do
  let(:key) { "part-1" }
  let(:sections_xml) do
    member_xml(<<~XML)
      <sections>
        <clause id="a"><title>One</title><p>One.</p></clause>
        <clause><title>Two</title><p>Two.</p></clause>
        <clause id="b"><title>Three</title>
          <clause><title>Nested</title><p>Nested.</p></clause>
        </clause>
      </sections>
    XML
  end

  def model_for(xml)
    Metanorma::Standoc::Document::Root.from_xml(xml)
  end

  def collection_for(keys)
    Metanorma::DocumentCollection::Root.new(
      doc_container: keys.map do |id|
        Metanorma::DocumentCollection::DocContainer.new(id: id)
      end,
    )
  end

  def member_xml(body)
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata><title>Member</title></bibdata>
        #{body}
      </metanorma>
    XML
  end

  describe Metanorma::Document::Site::Graph do
    it "numbers id-less anchors from a per-document counter" do
      graph = described_class.new(
        collection_for([key]),
        documents: { key => model_for(sections_xml) },
        hash_content: false,
      )
      prefix = "doc-#{key.unpack1('H*')}"
      expected = [
        "#{prefix}--id-#{'a'.unpack1('H*')}",
        "#{prefix}--section-2",
        "#{prefix}--id-#{'b'.unpack1('H*')}",
        "#{prefix}--section-4",
      ]
      expect(graph.nodes.map(&:anchor)).to eq(expected)

      rebuilt = described_class.new(
        collection_for([key]),
        documents: { key => model_for(sections_xml) },
        hash_content: false,
      )
      expect(rebuilt.nodes.map(&:anchor)).to eq(expected)
    end
  end

  describe Metanorma::Document::Site::Builder do
    it "precomputes the model-to-node map once per builder" do
      root = model_for(sections_xml)
      builder = described_class.new(
        collection_for([key]),
        documents: { key => root },
      )
      map = builder.sections_by_model

      expect(map.compare_by_identity?).to be(true)
      expect(builder.sections_by_model).to equal(map)
      expect(map.size).to eq(4)
      map.each do |model, node|
        expect(map[node.model]).to equal(node)
        expect(node.model).to equal(model)
      end
    end
  end

  describe Metanorma::Document::Site::CollectionLoader do
    let(:root) { Dir.mktmpdir("site-cache") }
    let(:out) { Dir.mktmpdir("site-cache-out") }

    after do
      FileUtils.remove_entry(root)
      FileUtils.remove_entry(out)
    end

    def member(dir, body)
      path = File.join(root, "documents", dir, "document.presentation.xml")
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, member_xml(body))
    end

    def build
      described_class.build(
        Metanorma::Document::CLI::ToSiteOptions.new(input: root, output: out),
      )
    end

    it "builds pages, images and the report from the shared indexes" do
      image = File.join(root, "documents", "part-1", "images", "pic.png")
      FileUtils.mkdir_p(File.dirname(image))
      FileUtils.cp("spec/assets/rice_image1.png", image)

      member("part-1", <<~XML)
        <sections>
          <clause id="a"><title>One</title>
            <p>See <xref target="b"/>.</p>
            <figure id="f1"><image src="images/pic.png" mimetype="image/png"/></figure>
          </clause>
          <clause><title>Two</title><p>Body.</p></clause>
          <clause id="b"><title>Three</title><p>End.</p></clause>
        </sections>
      XML

      report = build

      expect(report.failed?).to be(false)
      expect(report.pages).to eq(4)
      expect(report.links).to eq(internal: 1)
      expect(report.documents["part-1"]).to include(
        pages: 4,
        missing: 0,
        broken_fragments: 0,
        links: { internal: 1 },
      )

      copied = File.join(out, "part-1", "assets", "images", "pic.png")
      expect(File.file?(copied)).to be(true)

      clause_page = File.read(File.join(out, "part-1", "clauses", "1.html"))
      document_page = File.read(File.join(out, "part-1", "index.html"))
      expect(clause_page).to include("../assets/images/pic.png")
      expect(clause_page).to include('href="3.html"')
      expect(document_page).to include("clauses/1.html")
      expect(document_page).not_to include("images/pic.png")
    end
  end
end
