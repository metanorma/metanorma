# frozen_string_literal: true

require "spec_helper"
require "moxml"
require "metanorma/docx"

# The presentation XML is prepared once as a Moxml tree; the model
# parse, the cover renderer and the page fields derive from that tree
# instead of re-parsing (or re-serialising) it.
RSpec.describe "DOCX presentation XML derivation" do # rubocop:disable RSpec/DescribeClass
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata type="standard">
          <title language="en" type="main">Doc title</title>
          <docidentifier primary="true" type="X">X 9001</docidentifier>
          <edition language="">2</edition>
        </bibdata>
        <metanorma-extension>
          <presentation-metadata>
            <doc-toc-heading-levels>3</doc-toc-heading-levels>
          </presentation-metadata>
        </metanorma-extension>
        <sections><clause id="c1" displayorder="1">
          <fmt-title depth="1">1.<tab/>Scope</fmt-title><p id="p0">Body.</p>
        </clause></sections>
      </metanorma>
    XML
  end

  def parsed_root(source = xml)
    Moxml.parse(source).root
  end

  describe Metanorma::Docx::XmlPreparer do
    it "prepares a document root in place and records its ToC depth" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      root = parsed_root
      preparer = described_class.new

      expect(preparer.prepare_root(root)).to be(root)
      expect(preparer.toc_levels).to eq(3)
      expect(root.at_xpath("./*[local-name()='metanorma-extension']"))
        .to be_nil
    end

    it "prepares a collection member root without touching its siblings" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      collection = Moxml.parse(<<~XML)
        <metanorma-collection>
          <doc-container>
            <metanorma xmlns="https://www.metanorma.org/ns/standoc" flavor="standoc">
              <metanorma-extension><presentation-metadata><doc-toc-heading-levels>3</doc-toc-heading-levels></presentation-metadata></metanorma-extension>
              <bibdata type="standard"><title>One</title></bibdata>
              <sections><clause id="c1"><p>One.</p></clause></sections>
            </metanorma>
          </doc-container>
          <doc-container>
            <metanorma xmlns="https://www.metanorma.org/ns/standoc" flavor="standoc">
              <metanorma-extension><presentation-metadata><doc-toc-heading-levels>2</doc-toc-heading-levels></presentation-metadata></metanorma-extension>
              <bibdata type="standard"><title>Two</title></bibdata>
              <sections><clause id="c2"><p>Two.</p></clause></sections>
            </metanorma>
          </doc-container>
        </metanorma-collection>
      XML
      members = collection.xpath(
        "/*/*[local-name()='doc-container']/*[local-name()='metanorma']",
      )
      preparer = described_class.new

      root = preparer.prepare_root(members.first)

      expect(preparer.toc_levels).to eq(3)
      expect(root.at_xpath("./*[local-name()='metanorma-extension']"))
        .to be_nil
      expect(members.last
        .at_xpath("./*[local-name()='metanorma-extension']")).not_to be_nil
    end

    it "returns the prepared XML from prepare" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      prepared = described_class.new.prepare(xml)

      expect(prepared).not_to include("metanorma-extension")
      expect(prepared).to include("Scope")
    end
  end

  describe Metanorma::Docx::Bibdata do
    it "extracts a namespace-free copy without mutating the document" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      root = parsed_root

      bib = described_class.extract(root)

      expect(bib.name).to eq("bibdata")
      expect(bib.xpath("docidentifier").map(&:text)).to eq(["X 9001"])
      xpath = "./*[local-name()='bibdata']/*[local-name()='docidentifier']"
      expect(root.at_xpath(xpath)).not_to be_nil
    end

    it "returns nil when the document has no bibdata" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      root = parsed_root("<metanorma><sections/></metanorma>")

      expect(described_class.extract(root)).to be_nil
    end
  end

  describe Metanorma::Docx::PageFields do
    it "reads the page fields from the prepared bibdata" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      bib = Metanorma::Docx::Bibdata.extract(parsed_root)

      expect(described_class.new(bib).to_h).to eq(
        identifier: "X 9001", year: nil, holder: "", publisher: "",
        agency: "", title: "Doc title", edition: "2"
      )
    end

    it "is empty without bibdata" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      expect(described_class.new(nil).to_h).to eq(
        identifier: nil, year: nil, holder: "", publisher: "",
        agency: "", title: nil, edition: nil
      )
    end

    it "reads the page fields from the prepared document root" do
      expect(described_class.new(parsed_root).to_h[:identifier])
        .to eq("X 9001")
    end
  end

  describe Metanorma::Docx::CoverRenderer do
    def resolver
      Metanorma::Docx::StyleResolver.new(
        Metanorma::Docx::StyleMapping.new, Metanorma::Docx::Context.new
      )
    end

    it "draws the cover lines from the prepared bibdata" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      bib = Metanorma::Docx::Bibdata.extract(parsed_root)
      doc = Uniword::Builder::DocumentBuilder.new

      lines = described_class.new(resolver: resolver).render(bib, doc)

      expect(lines).to eq(["X 9001", "Edition 2"])
    end

    it "draws no cover lines without bibdata" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      doc = Uniword::Builder::DocumentBuilder.new

      lines = described_class.new(resolver: resolver).render(nil, doc)

      expect(lines).to eq([])
    end

    it "draws the cover lines from the prepared document root" do
      doc = Uniword::Builder::DocumentBuilder.new

      lines = described_class.new(resolver: resolver).render(parsed_root, doc)

      expect(lines).to eq(["X 9001", "Edition 2"])
    end
  end

  describe "model parsing from a prepared tree" do
    let(:host) { Class.new { include Metanorma::Docx::ModelUtils }.new }

    it "builds the same model as parsing the XML string" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      source = xml.sub(/\A<\?xml[^>]*\?>/, "")
      klass = Metanorma::Standoc::Document::Root
      from_string = klass.from_xml(source)

      from_document = host.parse_model_with_ordering(
        klass, Moxml.parse(source)
      )
      from_root = host.parse_model_with_ordering(
        klass, parsed_root(source)
      )

      expect(Nokogiri::XML(from_document.to_xml).canonicalize)
        .to eq(Nokogiri::XML(from_string.to_xml).canonicalize)
      expect(Nokogiri::XML(from_root.to_xml).canonicalize)
        .to eq(Nokogiri::XML(from_string.to_xml).canonicalize)
    end
  end
end
