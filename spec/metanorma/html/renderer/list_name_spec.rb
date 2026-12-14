# frozen_string_literal: true

require "spec_helper"

# A list can carry a title (<name>). The list models did not map it, so
# the title never reached the page.
RSpec.describe "HTML renderer list title" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  def list(tag, klass)
    klass.from_xml(
      "<#{tag} xmlns='https://www.metanorma.org/ns/standoc' id='l1'>" \
      "<name id='n1'>Widget parts</name>" \
      "<fmt-name id='f1'>" \
      "<semx element='name' source='n1'>Widget parts</semx></fmt-name>" \
      "<li id='i1'><p id='p1'>Sprocket.</p></li></#{tag}>",
    )
  end

  {
    "ul" => Metanorma::Document::Components::Lists::UnorderedList,
    "ol" => Metanorma::Document::Components::Lists::OrderedList,
  }.each do |tag, klass|
    it "renders the title of a #{tag} once, before its items" do
      html = renderer.render(list(tag, klass))

      expect(html.scan("Widget parts").size).to eq(1)
      expect(html.index("Widget parts")).to be < html.index("Sprocket.")
    end
  end

  it "renders a title that has no fmt-name" do
    ul = Metanorma::Document::Components::Lists::UnorderedList.from_xml(
      "<ul xmlns='https://www.metanorma.org/ns/standoc' id='l2'>" \
      "<name>Spare parts</name><li><p>Cog.</p></li></ul>",
    )

    expect(renderer.render(ul)).to include("Spare parts")
  end
end
