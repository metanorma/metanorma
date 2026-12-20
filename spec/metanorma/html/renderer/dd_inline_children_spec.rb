# frozen_string_literal: true

require "spec_helper"

# A definition can be written straight into <dd> with inline formatting
# (a unit with sub- and superscripts). The dd model mapped only block
# children, so the formatted parts were lost.
RSpec.describe "HTML renderer definition with inline formatting" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "keeps the formatted parts of the definition" do
    dl = Metanorma::Document::Components::Lists::DefinitionList.from_xml(
      "<dl xmlns='https://www.metanorma.org/ns/standoc' id='dl1'><dt>Avoid:</dt>" \
      "<dd id='dd1'>“9 kg H<sub>2</sub>O/m<sup>3</sup>, <em>wet</em>, " \
      "<strong>raw</strong>, <tt>w1</tt>”</dd></dl>",
    )

    html = renderer.render_definition_list(dl)

    expect(html).to include("“9 kg H<sub>2</sub>O/m<sup>3</sup>, <em>wet</em>, " \
                            "<strong>raw</strong>, <tt>w1</tt>”")
  end
end
