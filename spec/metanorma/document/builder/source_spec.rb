# frozen_string_literal: true

require_relative "../../../spec_helper"

RSpec.describe Metanorma::Document::Builder::Source do
  let(:core) { Ceradoc::CoreModel }

  def stem_blocks(document)
    blocks = []
    walk = lambda do |node|
      case node
      when Array then node.each { |child| walk.call(child) }
      when core::StemBlock then blocks << node
      else
        if node.is_a?(Lutaml::Model::Serializable)
          node.class.attributes.each_key do |name|
            value = node.public_send(name)
            walk.call(value) if value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
          end
        end
      end
    end
    walk.call(Array(document.children))
    blocks
  end

  describe "format adapters" do
    it "serves each Ceradoc format through the adapter that declared it" do
      expect(described_class.adapter_for(:asciidoc)).to eq(described_class::AsciiDoc)
      expect(described_class.adapter_for(:adoc)).to eq(described_class::AsciiDoc)
      expect(described_class.adapter_for("markdown")).to eq(described_class::Markdown)
    end

    it "parses any other Ceradoc format through the generic adapter" do
      expect(described_class.adapter_for(:latex)).to eq(described_class::Format)
      expect(described_class.adapter_for(:html)).to eq(described_class::Format)
    end
  end

  describe "AsciiDoc" do
    it "names the notation of each stem block from its style" do
      source = <<~'ADOC'
        = Example

        [stem]
        ++++
        x^2
        ++++

        [latexmath]
        ++++
        \frac{1}{2}
        ++++
      ADOC
      blocks = stem_blocks(described_class.parse(source, format: :asciidoc))

      expect(blocks.map(&:language)).to eq(%w[asciimath latex])
    end

    it "follows the document's stem attribute for the unqualified stem" do
      source = "= Example\n:stem: latexmath\n\n[stem]\n++++\n\\sqrt{2}\n++++\n"
      blocks = stem_blocks(described_class.parse(source, format: :asciidoc))

      expect(blocks.map(&:language)).to eq(["latex"])
    end
  end

  describe "Markdown" do
    it "parses to the CoreModel with the title as the document title" do
      document = described_class.parse("# Example\n\nText.\n", format: :markdown)

      expect(document).to be_a(core::DocumentElement)
      expect(document.title).to eq("Example")
      expect(Array(document.children).grep(core::SectionElement)).to be_empty
    end
  end
end
