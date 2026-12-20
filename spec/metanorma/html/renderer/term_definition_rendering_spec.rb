# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# Term definition prose reaching the emitter through <fmt-definition>
# (issue #204): the container declares no mixed/ordered content, so the
# parse captures no element_order — the walk must fall back to the
# declared element mapping instead of silently rendering nothing.
RSpec.describe "term fmt-definition rendering" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  describe "walk_ordered over a container without element_order" do
    let(:fmt_definition) do
      Metanorma::Standoc::Document::Terms::FmtDefinition.from_xml(
        "<fmt-definition id='d1'>" \
        "<semx element='definition' source='_b'><p id='_p'>rice retaining " \
        "its husk after threshing</p></semx>" \
        "</fmt-definition>",
      )
    end

    it "yields the mapped element children in declaration order" do
      events = []
      walked = renderer.walk_ordered(fmt_definition) do |type, obj|
        events << [type, obj.class.name.split("::").last]
      end

      expect(walked).to be(true)
      expect(events).to eq([[:element, "FmtDefinitionSemx"]])
    end

    it "walks the semx slice down to the definition paragraph" do
      semx = fmt_definition.semx.first
      events = []
      renderer.walk_ordered(semx) { |type, obj| events << [type, obj.class] }

      expect(events).to include(
        [:element, Metanorma::Document::Components::Paragraphs::ParagraphBlock],
      )
    end

    it "walks a model without a block (order probe) without yielding" do
      expect(renderer.walk_ordered(fmt_definition)).to be(true)
    end
  end

  # A definition may carry formulas, tables and figures besides prose
  # (isodoc verbal-definition); they must reach the page.
  describe "block children beyond prose" do
    it "renders a formula held in the definition" do
      formula = Metanorma::Document::Components::AncillaryBlocks::FormulaBlock.from_xml(
        "<formula id='f1'><fmt-name>(1)</fmt-name>" \
        "<fmt-stem type='MathML'><semx element='stem' source='s1'>" \
        "<math xmlns='http://www.w3.org/1998/Math/MathML'>" \
        "<mi>q</mi><mo>=</mo><mn>7</mn></math></semx></fmt-stem></formula>",
      )

      html = renderer.render_fmt_definition_child(formula).to_s

      expect(html).to include('id="f1"')
      expect(html).to include("formula-number\">(1)</span>")
    end
  end

  # to-site renders the same model once per page, so a render that grows
  # the model breaks a later page (the definition became its own child and
  # the labeller recursed until the stack ran out).
  it "leaves the definition's children as parsed" do
    term = Metanorma::Standoc::Document::Terms::Term.from_xml(
      "<term id='t1'><preferred><expression><name>husk</name></expression>" \
      "</preferred><fmt-definition id='d1'><semx element='definition' " \
      "source='_b'><p id='_p'>dry outer cover</p></semx></fmt-definition></term>",
    )
    parsed = term.fmt_definition.semx.to_a.dup

    2.times { renderer.render(term) }

    expect(term.fmt_definition.semx.to_a).to eq(parsed)
  end

  describe "full-document emit of the failing shape" do
    let(:xml_path) do
      File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                       __dir__)
    end
    let(:doc) { Metanorma::Iso::Document::Root.from_xml(File.read(xml_path)) }
    let(:html) { Metanorma::Html::Generator.generate(doc) }

    it "renders the definition prose inside the term entry" do
      expect(html).to include("rice retaining its husk after threshing")
    end

    it "keeps the document definition-list count at the native level" do
      # The fixture carries four <dl> elements (clause-embedded
      # definitions); the fix must not mint new definition lists
      # elsewhere.
      expect(html.scan(/<dl[ >]/).size).to eq(4)
    end
  end
end
