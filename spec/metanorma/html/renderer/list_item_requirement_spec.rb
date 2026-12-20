# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# A requirement, recommendation or permission can stand in a list item
# (a numbered list of guidance, each item holding its recommendation);
# its text must reach the page.
RSpec.describe "HTML renderer requirement inside a list item" do
  def render_list(xml)
    list = Metanorma::Document::Components::Lists::OrderedList.from_xml(xml)
    Metanorma::Html::StandardRenderer.new.render(list)
  end

  %w[requirement recommendation permission].each do |kind|
    it "renders a #{kind} held in the item" do
      html = render_list(<<~XML)
        <ol id="o1"><li id="l1"><p id="p1">Bridges.</p>
          <#{kind} id="r1" model="default"><description>
            <p id="p2">Roofed bridges get no top surface model.</p>
          </description></#{kind}>
        </li></ol>
      XML
      expect(html).to include("Bridges.", "Roofed bridges get no top surface model.")
    end
  end
end
