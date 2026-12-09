# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# The presentation layer writes the body of a requirement, recommendation
# or permission inside <fmt-provision> as <div type="requirement-..."> with
# a semx slice. The provision model had no receiver for that div, so only
# the label rendered and the statement text vanished.
RSpec.describe "requirement provision rendering" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  let(:recommendation) do
    Metanorma::Document::Components::Blocks::RecommendationModel.from_xml(
      "<recommendation id='_r1' model='default' obligation='recommendation'>" \
      "<fmt-name><span class='fmt-caption-label'>" \
      "<span class='fmt-element-name'>Recommendation</span> 1</span></fmt-name>" \
      "<fmt-provision id='_r1'><p>Obligation: recommendation</p>" \
      "<div type='requirement-description'>" \
      "<semx element='description' source='_d1'>" \
      "<p id='_p1'>Follow the stated process.</p>" \
      "<ul id='_u1'><li id='_l1'><p id='_p2'>first step</p></li></ul>" \
      "</semx></div></fmt-provision></recommendation>",
    )
  end

  it "maps the provision division with its type and semx slice" do
    division = recommendation.fmt_provision.division.first

    expect(division.type).to eq("requirement-description")
    expect(division.semx.first.p.first.text).to eq(["Follow the stated process."])
  end

  it "renders the statement text and its list, not only the label" do
    html = renderer.render(recommendation)

    expect(html).to include("Recommendation")
    expect(html).to include("Obligation: recommendation")
    expect(html).to include("Follow the stated process.")
    expect(html).to include("first step")
  end

  it "renders requirements and permissions the same way" do
    requirement = Metanorma::Document::Components::Blocks::RequirementModel
      .from_xml(
        "<requirement id='_q1' model='default'><fmt-provision id='_q1'>" \
        "<div type='requirement-description'><semx element='description' " \
        "source='_d2'><p id='_p3'>The system shall do X.</p></semx></div>" \
        "</fmt-provision></requirement>",
      )

    expect(renderer.render(requirement)).to include("The system shall do X.")
  end
end
