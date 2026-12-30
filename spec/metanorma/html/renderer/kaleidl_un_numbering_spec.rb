# frozen_string_literal: true

require "spec_helper"

# UN numbers a clause holding paragraphs and no subclauses from one
# running paragraph sequence (restarting in each annex), and every
# admonition as a box. The invented fixture carries the wrong number 90,
# so kaleidl's numbers are visible. A box prints its whole number whatever
# the fixture's marker says.
RSpec.describe "kaleidl UN numbering" do
  def render(flavor, profile: File.join(fixtures, "un_label_style.lml"),
             preface: "", document: nil)
    registry = Metanorma::Core::FlavorRegistry.new.register(
      Metanorma::Core::Flavor.new(name: flavor.to_sym,
                                  model_root: "Metanorma::Standoc::Document::Root"),
    )
    allow(Metanorma::Core::Flavors).to receive(:table).and_return(registry)
    allow(Metanorma::Html::LabelProfile).to receive(:path_for)
      .and_return(profile)
    renderer = Metanorma::Html::StandardRenderer.new
    document ||= Metanorma::Standoc::Document::Root
      .from_xml(source(flavor).sub("<sections>", "#{preface}<sections>"))
    renderer.generate_body(document,
                           theme: Metanorma::Html::Theme.load("iso"))
    renderer
  end

  def source(flavor)
    File.read(File.join(fixtures, "un.presentation.xml"))
      .sub('flavor="un"', %(flavor="#{flavor}"))
  end

  def fixtures
    File.expand_path("../../../fixtures/label_parity", __dir__)
  end

  def numbers(renderer, ids)
    ids.to_h { |id| [id, renderer.kaleidl_number(id)] }
  end

  it "runs paragraph numbers across clauses and restarts them in an annex" do
    expect(numbers(render("un"), %w[one a sub b c d two e last first f g second h]))
      .to eq("one" => "I", "a" => "1", "sub" => "A", "b" => "2", "c" => "3",
             "d" => "4", "two" => "II", "e" => "5", "last" => "A",
             "first" => "A", "f" => "1", "g" => "2",
             "second" => "B", "h" => "2")
  end

  it "numbers admonitions as boxes, by annex inside an annex" do
    expect(numbers(render("un"), %w[box1 skip box2 box3]))
      .to eq("box1" => "1", "skip" => nil, "box2" => "2", "box3" => "A.1")
  end

  it "skips an unnumbered annex clause and all under it" do
    expect(numbers(render("un"), %w[skipped under refs h]))
      .to eq("skipped" => nil, "under" => nil, "refs" => "1", "h" => "2")
  end

  it "counts a box under an unnumbered annex clause" do
    expect(numbers(render("un"), %w[underbox box4]))
      .to eq("underbox" => "B.1", "box4" => "B.2")
  end

  it "numbers no paragraph of the bibliography, and its boxes by section" do
    expect(numbers(render("un"), %w[bibclause bibbox clausebox clausebox2]))
      .to eq("bibclause" => nil, "bibbox" => "1", "clausebox" => "1",
             "clausebox2" => "2")
  end

  it "counts the boxes of normative references from 1 too" do
    document = source("un").sub('id="bib" anchor="bib" normative="false"',
                                'id="bib" anchor="bib" normative="true"')
    renderer = render("un", document: Metanorma::Standoc::Document::Root
      .from_xml(document))
    expect(numbers(renderer, %w[box2 bibbox clausebox]))
      .to eq("box2" => "2", "bibbox" => "1", "clausebox" => "1")
  end

  it "prints its number over a marker that names the box by its anchor" do
    document = source("un").sub('<admonition id="box1" anchor="box1"',
                                '<admonition id="box1-id" anchor="box1"')
    renderer = render("un", document: Metanorma::Standoc::Document::Root
      .from_xml(document))
    marker = Metanorma::Document::Components::Inline::SemxElement
      .new(element_attr: "autonum", source: "box1")
    expect(renderer.kaleidl_autonum(marker)).to eq("1")
  end

  it "leaves a cross-reference as written when the caption is plain text" do
    renderer = render("un")
    printed = %w[box1 box2].map do |id|
      renderer.kaleidl_autonum(
        Metanorma::Document::Components::Inline::SemxElement
          .new(element_attr: "autonum", source: id),
      )
    end
    expect(printed).to eq(["1", nil])
  end

  it "takes no paragraph number for a preface introduction" do
    body = "<clause id='in'><title>T</title><p id='p-in'>x</p></clause>"
    renderer = render("un", preface: "<preface><introduction id='intro'>" \
                                     "#{body}</introduction></preface>")
    expect(numbers(renderer, %w[in a])).to eq("in" => nil, "a" => "1")
  end

  it "finds a paragraph clause in a model built without parse order" do
    document = Metanorma::Standoc::Document::Root.from_xml(source("un"))
    document.sections.clause.first.clause.first.element_order = []
    renderer = render("un", document: document)
    expect(numbers(renderer, %w[a b])).to eq("a" => "1", "b" => "2")
  end

  it "applies the same conventions to a profile the caller passes" do
    renderer = render("un")
    renderer.generate_full_document(
      Metanorma::Standoc::Document::Root.from_xml(source("un")),
      theme: Metanorma::Html::Theme.load("iso"),
      labeller_profile: File.join(fixtures, "un_label_style.lml"),
    )
    expect(numbers(renderer, %w[a box1])).to eq("a" => "1", "box1" => "1")
  end

  it "prints an annex box's whole number over another presentation number" do
    expect(numbers(render("un"), %w[box4])).to eq("box4" => "B.2")
  end

  # metanorma-un's own profile has neither labeller yet.
  it "keeps isodoc's numbers for a profile with no paragraph or box" do
    profile = File.expand_path("../../../../data/label_profiles/" \
                               "iso_label_style.lml", __dir__)
    expect(numbers(render("un", profile: profile), %w[a box1 bibbox two]))
      .to eq("a" => nil, "box1" => nil, "bibbox" => nil, "two" => "2")
  end

  it "keeps another flavor's clauses and admonitions as they were" do
    expect(numbers(render("itu"), %w[a d box1]))
      .to eq("a" => "A", "d" => nil, "box1" => nil)
  end
end
