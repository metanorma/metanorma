# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Sts::Transformer::NoteTransformer do
  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :note_spec,
      reader_class: Metanorma::Iso::Document::Root,
    )
  end
  let(:input_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
          <title language="en" type="main">Examples</title>
          <language>en</language>
        </bibdata>
        <sections>
          <clause id="scope"><title>Scope</title>
            <p>The JSON object is shown in <xref target="example-a-1"/>.</p>
            <example anchor="example-a-1">
              <p>The fully expanded JSON object.</p>
            </example>
            <example>
              <p>An unanchored example.</p>
            </example>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:sts_xml) { Metanorma::Document::Sts.convert(input_xml, profile: profile) }
  let(:schema) do
    path = File.join(Gem.loaded_specs.fetch("sts").full_gem_path,
                     "reference-docs/NISO-STS-extended-1-2-MathML3-XSD",
                     "NISO-STS-extended-1-mathml3.xsd")
    Moxml.new.xsd_file(path)
  end

  it "carries the semantic anchor as the xref'd example's id" do
    expect(sts_xml).to include('<non-normative-example id="example-a-1">')
  end

  it "leaves unanchored examples without an id" do
    expect(sts_xml.scan("<non-normative-example>").length).to eq(1)
    expect(sts_xml.scan("<non-normative-example id=").length).to eq(1)
  end

  it "keeps the xref resolvable under the XSD's ID/IDREF integrity" do
    errors = schema.validate(sts_xml)
    expect(errors).to be_empty
  end
end
