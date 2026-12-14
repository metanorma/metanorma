# frozen_string_literal: true

require "spec_helper"

# Presentation XML wraps the body of a note in a bibliography entry in
# <semx>. The note had no paragraph of its own, so its whole content
# (label metadata included) was printed, and then its body again.
RSpec.describe "HTML renderer note inside a formatted reference" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "prints the label and the body once, without link-target labels" do
    note = Metanorma::Document::Components::Blocks::NoteBlock.from_xml(
      "<note xmlns='https://www.metanorma.org/ns/standoc' id='n1'>" \
      "<fmt-name id='f1'>NOTE 1</fmt-name>" \
      "<fmt-xref-label>Widget annex, Note 1</fmt-xref-label>" \
      "<semx element='note' source='n1'>" \
      "<p id='p1'>Invented note on the widget reference.</p></semx></note>",
    )

    html = renderer.render(note)

    expect(html.scan("Invented note on the widget reference.").size).to eq(1)
    expect(html.scan("NOTE 1").size).to eq(1)
    expect(html).not_to include("Widget annex")
  end
end
