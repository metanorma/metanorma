# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# An annotation read only its <p> children, so a review comment whose body
# is a list (all 33 in mn-samples-iso rice-2023) parsed with no content.
RSpec.describe Metanorma::Standoc::Document::AnnotationContainer::Annotation do
  let(:annotation) do
    described_class.from_xml(<<~XML)
      <annotation id="_a1" reviewer="ISO" from="c1" to="c1" date="20230101T00:00:00Z">
      <ul id="_u1"><li><p>Check the units.</p></li></ul>
      <p id="_p1">Then the rest.</p>
      <ol id="_o1"><li><p>First step.</p></li></ol>
      <dl id="_d1"><dt>AC</dt><dd><p>alternating current</p></dd></dl>
      <note id="_n1"><p>A note in the comment.</p></note>
      </annotation>
    XML
  end

  it "reads the attributes" do
    expect([annotation.id, annotation.reviewer, annotation.from])
      .to eq %w[_a1 ISO c1]
  end

  it "reads a list body" do
    expect(annotation.unordered_lists.size).to eq 1
  end

  it "still reads paragraphs" do
    expect(annotation.paragraphs.size).to eq 1
  end

  it "gives the blocks in element order" do
    kinds = annotation.blocks.map { |b| b.class.name.split("::").last }

    expect(kinds).to eq %w[UnorderedList ParagraphBlock OrderedList
                           DefinitionList NoteBlock]
  end

  it "keeps the text of every block on output" do
    xml = annotation.to_xml

    expect(xml).to include("Check the units.", "Then the rest.", "First step.",
                           "alternating current", "A note in the comment.")
  end

  it "is read through the container" do
    container = Metanorma::Standoc::Document::AnnotationContainer.from_xml(
      "<annotation-container>#{annotation.to_xml}</annotation-container>",
    )

    expect(container.annotations.first.unordered_lists.size).to eq 1
  end
end
