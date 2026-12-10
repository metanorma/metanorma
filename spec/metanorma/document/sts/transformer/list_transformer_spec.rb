# frozen_string_literal: true

require "spec_helper"
require "tempfile"

RSpec.describe Metanorma::Document::Sts::Transformer::ListTransformer do
  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :definition_math_spec,
      dtd_version: "1.2",
      reader_class: Metanorma::Iso::Document::Root,
    )
  end
  let(:definitions) do
    <<~XML
      <dl>
        <dt><stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>w</mi></math></stem></dt>
        <dd><p>est la teneur en eau;</p></dd>
        <dt><stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><msub><mi>m</mi><mi>D</mi></msub></math></stem></dt>
        <dd><p>est la masse sèche;</p></dd>
        <dt><stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><msub><mi>m</mi><mi>S</mi></msub></math></stem></dt>
        <dd><p>est la masse de la prise d'essai;</p></dd>
        <dt><stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><msub><mi>m</mi><mn>1</mn></msub></math></stem></dt>
        <dd><p>est la première masse;</p></dd>
        <dt><stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><msub><mi>m</mi><mn>2</mn></msub></math></stem></dt>
        <dd><p>est la seconde masse.</p></dd>
        <dt>masse <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>m</mi></math></stem> finale</dt>
        <dd><p>Texte et symbole.</p></dd>
        <dt>riz</dt><dd><p>Terme sans mathématiques.</p></dd>
      </dl>
    XML
  end
  let(:input_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard"><title language="fr" type="main">Riz</title><language>fr</language></bibdata>
        <sections><clause id="scope"><title>Symboles</title>#{definitions}</clause></sections>
      </metanorma>
    XML
  end
  let(:sts_xml) { Metanorma::Document::Sts.convert(input_xml, profile: profile) }

  before { Metanorma::Document::Sts::Profiles.register(profile) }
  after { Metanorma::Document::Sts::Profiles.delete(profile.name) }

  shared_examples "mathematical terms" do
    it "keeps all five RICE symbols and their subscripts as MathML" do
      terms = Sts::NisoSts::Standard.from_xml(sts_xml).body.sec.first.def_list.first.def_item.map(&:term)
      expect(terms.first(5).map { |term| term.inline_formula.size }).to eq([1, 1, 1, 1, 1])
      expect(sts_xml).to include("<mml:mi>w</mml:mi>")
      subscripts = { "D" => "mi", "S" => "mi", "1" => "mn", "2" => "mn" }
      subscripts.zip(terms[1, 4]).each do |(subscript, tag), term|
        expect(term.to_xml).to include("<msub><mi>m</mi><#{tag}>#{subscript}</#{tag}></msub>")
      end
    end

    it "keeps text around a formula in order and preserves ordinary terms" do
      expect(sts_xml).to match(%r{<term>masse <inline-formula>.*?<mml:mi>m</mml:mi>.*?</inline-formula> finale</term>}m)
      expect(sts_xml).to include("<term>riz</term>", "Terme sans mathématiques.")
    end

    it "validates the converted mathematical terms against the NISO STS 1.2 schema" do
      schema_path = File.join(Gem::Specification.find_by_name("sts").gem_dir,
                              "reference-docs/NISO-STS-extended-1-2-MathML3-XSD",
                              "NISO-STS-extended-1-mathml3.xsd")
      schema = File.open(schema_path) { |file| Nokogiri::XML::Schema(file) }
      Tempfile.create(["definition-math", ".xml"]) do |file|
        file.write(sts_xml)
        file.flush
        expect(schema.validate(file.path)).to be_empty
      end
    end
  end

  it_behaves_like "mathematical terms"

  context "when calling the list transformer directly" do
    let(:sts_xml) do
      source = Metanorma::Document::Sts::Transformer::SourceDocument.parse(input_xml, profile: profile)
      context = Metanorma::Document::Sts::Transformer::Context.new(source, profile: profile)
      list = Metanorma::Document::Components::Lists::DefinitionList.from_xml(definitions)
      converted = described_class.new(context).transform_def_list(list)
      section = Sts::NisoSts::Section.new(
        title: Sts::NisoSts::Title.new(content: ["Symboles"]), def_list: [converted],
      )
      Sts::NisoSts::Standard.new(
        front: Sts::NisoSts::Front.new,
        body: Sts::NisoSts::Body.new(sec: [section]),
      ).to_xml
    end

    it_behaves_like "mathematical terms"
  end
end
