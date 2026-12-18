# frozen_string_literal: true

require_relative "../spec_helper"

# metanorma-ietf#380: a note directly inside a terms section was
# unreachable at parse - TermsSection mapped paragraphs, lists and
# term entries but no note
RSpec.describe "note mapping on terms sections" do
  # The grammar allows any basic block as prefatory material of both
  # sections; an unmapped one is dropped at parse
  let(:blocks) do
    { "ol" => :ordered_lists, "table" => :tables,
      "figure" => :figures, "svgmap" => :svgmaps,
      "imagemap" => :imagemaps, "columnbreak" => :columnbreaks,
      "formula" => :formulas, "example" => :examples,
      "note" => :notes, "sourcecode" => :sourcecode_blocks,
      "quote" => :quote_blocks, "pre" => :literal_blocks,
      "floating-title" => :floating_title, "key" => :key,
      "requirement" => :requirement,
      "recommendation" => :recommendation,
      "permission" => :permission, "form" => :form,
      "toc" => :toc_blocks, "pagebreak" => :pagebreak,
      "bookmark" => :bookmark }
  end

  it "parses a terms-section note into notes" do
    xml = <<~XML
      <terms id="_terms1" obligation="normative">
        <title>Terms and Definitions</title>
        <note id="_note1"><p>Term usage note.</p></note>
      </terms>
    XML

    terms = Metanorma::Standoc::Document::Sections::TermsSection.from_xml(xml)

    expect(terms.notes.length).to eq(1)
  end

  # OGC 17-069 writes a CAUTION straight into its terms section
  it "parses an admonition of a terms or definitions section" do
    xml = '<admonition id="_caution1" type="caution"><p>Add link.</p>' \
          "</admonition>"

    { terms: "TermsSection",
      definitions: "DefinitionSection" }.each do |tag, name|
      model = Metanorma::Standoc::Document::Sections.const_get(name)
      section = model.from_xml("<#{tag} id=\"_s1\">#{xml}</#{tag}>")

      expect(section.admonitions.map(&:id)).to eq(["_caution1"])
    end
  end

  %w[TermsSection DefinitionSection].each do |name|
    it "parses every basic block written directly in a #{name}" do
      model = Metanorma::Standoc::Document::Sections.const_get(name)
      tag = model.mappings_for(:xml).root_element
      xml = blocks.keys.map { |b| "<#{b} id=\"_#{b}\"/>" }.join

      section = model.from_xml("<#{tag} id=\"_s1\">#{xml}</#{tag}>")

      expect(blocks.values.reject { |a| Array(section.public_send(a)).one? })
        .to be_empty
    end
  end
end
