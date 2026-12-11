# frozen_string_literal: true

require "spec_helper"

# A section adopted from another document carries its rendered
# attribution as <fmt-source> directly in the clause. No renderer was
# registered for it, so the attribution was skipped.
RSpec.describe "HTML renderer section source" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "renders the attribution without the semantic origin" do
    source = Metanorma::Document::Components::Inline::FmtSourceElement.from_xml(
      "<fmt-source xmlns='https://www.metanorma.org/ns/standoc'>" \
      "<semx element='source' source='_s1'>" \
      "<origin bibitemid='ref1' type='inline' citeas=''><localityStack>" \
      "<locality type='clause'><referenceFrom>4.2</referenceFrom></locality>" \
      "</localityStack></origin>" \
      "<semx element='origin' source='_o1'><fmt-origin bibitemid='ref1' " \
      "type='inline' citeas='Widget Code'>Widget Code, " \
      "<span class='citesec'>4.2</span></fmt-origin></semx>" \
      "</semx></fmt-source>",
    )

    html = renderer.render(source)

    expect(html).to match(%r{<div class="source"><p>.*Widget Code, .*4\.2.*</p></div>}m)
      .and(satisfy { |out| out.scan("4.2").size == 1 })
  end
end
