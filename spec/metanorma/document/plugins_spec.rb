# frozen_string_literal: true

require "spec_helper"
require "metanorma/document/plugins"

RSpec.describe Metanorma::Document::Plugins do
  let(:plugins) { described_class.new }
  let(:source) do
    core::SourceBlock.new(id: "water", content: "H2O").tap do |node|
      node.set_metadata("style", "chem")
      node.set_attr("structure", "InChI=1S/H2O/h1H2")
    end
  end

  def core = Ceradoc::CoreModel
  def components = Metanorma::Document::Components

  def build(*nodes)
    document = core::DocumentElement.new(children: nodes)
    Ceradoc::Metanorma::Builder.build(document, plugins: plugins)
  end

  it "rejects conflicting registrations for the same style" do
    plugins.register_block_resolver(:chem) { raise "unexpected dispatch" }
    expect { plugins.register_block_resolver("chem", method(:sample_blocks)) }
      .to raise_error(ArgumentError, /Already registered: chem/)
  end

  it "reports a bad resolver result at the source path" do
    plugins.register_block_resolver(:chem) { "raw XML" }
    expect { build(source) }
      .to raise_error(ArgumentError, %r{Document component at document/})
  end

  context "with AsciiDoc block attributes" do
    let(:resolved) { [] }

    before do
      plugins.register_block_resolver(:chem) do |node, context|
        resolved << node
        components::AncillaryBlocks::FormulaBlock.new(id: context.id)
      end
    end

    def parse_header(header, after: "")
      doc = "= T\n\n== S\n\n[#{header}]\n----\nH2O\n----\n#{after}"
      root = Ceradoc::Metanorma::Builder.parse(doc, plugins: plugins)
      root.sections.clause.first
    end

    ["chem ", " chem", 'chem ,structure="x"'].each do |header|
      it "dispatches [#{header}] with whitespace around the style" do
        clause = parse_header(header)
        expect(clause.formulas.size).to eq(1)
      end
    end

    it "preserves named attributes when trimming the style" do
      parse_header(' chem ,structure="x"')
      expect(resolved.map { |node| node.attr("structure") }).to eq(["x"])
    end

    it "keeps the shorthand ID on both the source and the formula" do
      clause = parse_header("chem#w1")
      expect([resolved.map(&:id), Array(clause.formulas).map(&:id)])
        .to eq([["w1"], ["w1"]])
    end

    it "keeps the named ID on the source, formula and cross-reference" do
      clause = parse_header("chem,id=w9", after: "\nSee <<w9>>.\n")
      xml = Nokogiri::XML(clause.to_xml).remove_namespaces!
      expect([resolved.map(&:id), xml.xpath("//formula/@id").map(&:value),
              xml.xpath("//xref/@target").map(&:value)])
        .to eq([["w9"], ["w9"], ["w9"]])
    end

    it "passes the shorthand option to the registered style" do
      parse_header("chem%unnumbered")
      expect(resolved.map { |node| node.attr("options") }).to eq(["unnumbered"])
    end

    it "passes the shorthand role to the registered style" do
      parse_header("chem.big")
      expect(resolved.map { |node| node.attr("role") }).to eq(["big"])
    end

    it "keeps combined shorthand and named attributes together" do
      parse_header('chem.big#w1%unnumbered.red,structure="water"')
      expect(resolved.map { |n| [n.metadata("style"), n.id, n.attr] })
        .to eq([["chem", "w1", { "role" => "big red", "options" => "unnumbered",
                                 "structure" => "water" }]])
    end
  end

  context "with a [chem] resolver" do
    before do
      plugins.register_block_resolver(:chem) do |node, context|
        formula = components::AncillaryBlocks::FormulaBlock.new(id: context.id)
        data = { source: node.content, structure: node.attr("structure") }
        described_class.bind_data(formula, :asciichem, data)
      end
    end

    let(:root) do
      before = core::ParagraphBlock.new(content: "Before")
      after = core::ParagraphBlock.new(content: "After")
      build(before, source, after)
    end
    let(:formula) { root.sections.clause.first.formulas.first }

    it "inserts the formula in the authored position with its anchor" do
      xml = Nokogiri::XML(root.to_xml).remove_namespaces!
      expect(xml.xpath("//clause/*").map { |n| [n.name, n["id"], n.text] })
        .to match([["p", anything, "Before"], ["formula", "water", ""],
                   ["p", anything, "After"]])
    end

    def molecule_data(component)
      described_class.data_for(component, :asciichem)
    end

    def serialize_molecule(component)
      data = molecule_data(component)
      Nokogiri::XML::Builder.new do |out|
        out.molecule(data[:source], id: component.id, inchi: data[:structure])
      end.doc.root.to_xml
    end

    it "serializes the source and structure identity from the built formula" do
      expect(serialize_molecule(formula))
        .to eq('<molecule id="water" inchi="InChI=1S/H2O/h1H2">H2O</molecule>')
    end

    it "resolves an authored [chem] block through Builder.parse" do
      root = Ceradoc::Metanorma::Builder.parse(asciidoc, plugins: plugins)
      molecule = root.sections.clause.first.formulas.first
      expect(serialize_molecule(molecule))
        .to eq('<molecule id="water" inchi="InChI=1S/H2O/h1H2">H2O</molecule>')
    end

    it "keeps a single-line note alongside a resolved [chem] block" do
      doc = "#{asciidoc}\nNOTE: Keep the sample cool.\n"
      root = Ceradoc::Metanorma::Builder.parse(doc, plugins: plugins)
      xml = Nokogiri::XML(root.to_xml).remove_namespaces!
      note = xml.at_xpath("//formula[@id='water']/following-sibling::note/p")
      expect(note.text).to eq("Keep the sample cool.")
    end

    it "leaves unregistered source styles to Ceradoc in the same clause" do
      doc = "#{asciidoc}\n[source,ruby]\n----\nputs 1\n----\n"
      builder = Ceradoc::Metanorma::Builder
      root = builder.parse(doc, format: :adoc, plugins: plugins)
      block = root.sections.clause.first.sourcecode_blocks.first
      expect([block.lang, block.content]).to eq(["ruby", "puts 1"])
    end

    it "limits the style to parses using this registry" do
      builder = Ceradoc::Metanorma::Builder
      builder.parse(asciidoc, plugins: plugins)
      root = builder.parse(asciidoc)
      expect(root.sections.clause.first.sourcecode_blocks.first.id)
        .to eq("water")
    end

    it "uses one AsciiDoc frontend with and without a registry" do
      builder = Ceradoc::Metanorma::Builder
      builder.parse(asciidoc, plugins: nil)
      builder.parse(asciidoc, plugins: plugins)
      expect($LOADED_FEATURES.grep(%r{/ceradoc/asciidoc\.rb\z}).size).to eq(1)
    end

    it "keeps each block's structure when the source text repeats" do
      doc = "#{asciidoc}\n[chem,structure=second]\n----\nH2O\n----\n"
      root = Ceradoc::Metanorma::Builder.parse(doc, plugins: plugins)
      formulas = root.sections.clause.first.formulas
      expect(formulas.map { |f| molecule_data(f)[:structure] })
        .to eq(["InChI=1S/H2O/h1H2", "second"])
    end

    def asciidoc
      <<~ADOC
        = Samples

        == Liquids

        [[water]]
        [chem,structure="InChI=1S/H2O/h1H2"]
        ----
        H2O
        ----
      ADOC
    end

    it "leaves the source graph available to another build" do
      build(source)
      expect([source.metadata("style"), source.attr("structure")])
        .to eq(["chem", "InChI=1S/H2O/h1H2"])
    end

    it "keeps native source blocks alongside plugin blocks" do
      normal = core::SourceBlock.new(content: "code")
      section = build(source, normal).sections.clause.first
      expect(section.sourcecode_blocks.first.content).to eq("code")
    end

    it "recognizes styles preserved as element attributes" do
      source.metadata_entries = []
      source.set_attr("style", "chem")
      expect(formula.id).to eq("water")
    end

    it "avoids authored IDs when assigning a plugin block ID" do
      source.id = nil
      normal = core::SourceBlock.new(id: "_ceradoc_sourceblock_1")
      section = build(source, normal).sections.clause.first
      expect(section.formulas.first.id).to eq("_ceradoc_sourceblock_1_")
    end

    it "rejects duplicate authored IDs even on resolved blocks" do
      expect { build(source, core::ParagraphBlock.new(id: "water")) }
        .to raise_error(ArgumentError, /Duplicate authored ID/)
    end

    it "keeps registrations local to a flavor" do
      document = core::DocumentElement.new(children: [source])
      builder = Ceradoc::Metanorma::Builder
      expect { builder.build(document, plugins: described_class.new) }
        .to raise_error(Ceradoc::Metanorma::UnsupportedNode, /attributes/)
    end
  end

  it "renders a Lutaml data binding and inserts multiple components" do
    plugins.register_data_binding(:samples, method(:load_sample))
    plugins.register_block_resolver("chem", method(:sample_blocks))
    clause = build(source).sections.clause.first
    expect(clause.sourcecode_blocks.map(&:content)).to eq(["H2O", "second"])
  end

  def load_sample(text)
    components::TextElements::Asciiml.new(value: text)
  end

  def sample_blocks(node, context)
    sample = context.data(:samples, node.content)
    text = context.render("{{ sample.value }}", sample: sample)
    [text, "second"].map do |value|
      components::AncillaryBlocks::SourcecodeBlock.new(content: value)
    end
  end
end
