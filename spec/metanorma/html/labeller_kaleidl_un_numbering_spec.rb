# frozen_string_literal: true

require "spec_helper"

# UN numbers a clause holding paragraphs and no subclauses from one
# running paragraph sequence (restarting in each annex), and every
# admonition as a box. The invented fixture carries the wrong number 90,
# so kaleidl's numbers are visible. A box prints its whole number whatever
# the fixture's marker says.
RSpec.describe Metanorma::Html::Labeller do
  def register_flavor(flavor)
    root = "Metanorma::Standoc::Document::Root"
    entry = Metanorma::Core::Flavor.new(name: flavor.to_sym, model_root: root)
    registry = Metanorma::Core::FlavorRegistry.new.register(entry)
    allow(Metanorma::Core::Flavors).to receive(:table).and_return(registry)
  end

  def render(flavor, profile: nil, preface: "", document: nil)
    register_flavor(flavor)
    if profile
      allow(Metanorma::Html::LabelProfile).to receive(:path_for)
        .and_return(profile)
    end
    renderer = Metanorma::Html::StandardRenderer.new
    document ||= parse(source(flavor).sub("<sections>", "#{preface}<sections>"))
    theme = Metanorma::Html::Theme.load("iso")
    html = renderer.generate_body(document, theme: theme)
    yield html if block_given?
    renderer
  end

  def source(flavor)
    File.read(File.join(fixtures, "un.presentation.xml"))
      .sub('flavor="un"', %(flavor="#{flavor}"))
  end

  def fixtures
    File.expand_path("../../fixtures/label_parity", __dir__)
  end

  def numbers(renderer, ids)
    ids.to_h { |id| [id, renderer.kaleidl_number(id)] }
  end

  let(:section_ids) { %w[one a sub b c d two e last first f g second h] }
  let(:sections) do
    parse(File.read(File.join(fixtures, "un_sections.presentation.xml")))
  end
  let(:annex_xml) do
    File.read(File.join(fixtures, "un_annex.presentation.xml"))
  end
  let(:unnumbered_annex_xml) do
    File.read(File.join(fixtures, "un_unnumbered_annex.presentation.xml"))
  end
  let(:description_xml) do
    File.read(File.join(fixtures, "un_description.presentation.xml"))
  end

  it "runs paragraph numbers across clauses and restarts them in an annex" do
    expect(numbers(render("un"), section_ids)).to eq(
      "one" => "I", "a" => "1", "sub" => "A", "b" => "2", "c" => "3",
      "d" => "4", "two" => "II", "e" => "5", "last" => "A",
      "first" => "I", "f" => "1", "g" => "2", "second" => "II", "h" => "2"
    )
  end

  it "numbers admonitions as boxes, by annex inside an annex" do
    expect(numbers(render("un"), %w[box1 skip box2 box3]))
      .to eq("box1" => "1", "skip" => nil, "box2" => "2", "box3" => "I.1")
  end

  it "keeps the empty annex prefix in box captions and links" do
    render("un", document: parse(unnumbered_annex_xml)) do |html|
      expect(html).to include(">Box .1</span>", ">Box I.1</span>",
                              ">Box</span> .1</a>", ">Box</span> I.1</a>",
                              ">paragraph .1.1</a>")
    end
  end

  it "restarts boxes without consuming a number for an unnumbered annex" do
    xml = unnumbered_annex_xml.sub(' autonum="I"', "")
    renderer = render("un", document: parse(xml))
    expect(numbers(renderer, %w[A bx1 B bx2]))
      .to eq("A" => nil, "bx1" => ".1", "B" => "I", "bx2" => "I.1")
  end

  it "keeps the Chinese separator in annex captions and references" do
    render("un", document: parse(annex_xml)) do |html|
      expect(html).to include(">专栏I。1</span>", ">专栏I。1</a>",
                              ">paragraph I。1。I。1</a>", ">paragraph I。3.3</a>")
    end
  end

  def annex_with(section)
    xml = annex_xml.tr("。", ".")
      .sub('<clause id="A11">', %(<#{section} id="nested"/><clause id="A11">))
      .sub('<clause id="A2">', %(<#{section} id="root"/><clause id="A2">))
    parse(xml)
  end

  %w[terms definitions].each do |section|
    it "counts #{section} only at the annex root", :aggregate_failures do
      renderer = render("un", document: annex_with(section)) do |html|
        expect(html).to include(">paragraph I.1.I.1</a>",
                                ">paragraph I.3.I.2</a>")
      end
      expect(numbers(renderer, %w[nested root]).values).to eq([nil, "2"])
    end
  end

  it "formats author-set annex numbers as Roman in paragraph references" do
    xml = annex_xml.sub('<annex id="A"', '<annex id="A" number="6"')
      .sub('<clause id="A1"', '<clause id="A1" number="4"').tr("。", ".")
    render("un", document: parse(xml)) do |html|
      expect(html).to include(">paragraph VI.1.I.1", ">paragraph VI.2.I.2")
    end
  end

  def nested_boxes(container)
    box = '<admonition id="in"><p>Inner</p></admonition>'
    first = '<clause id="a"'
    parse(source("un").sub(first, container.sub("BOX", box) + first))
  end

  def iso_figures(container)
    box = '<admonition id="box"><figure id="nested"/></admonition>'
    parse(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <sections><clause id="chapter">
          <admonition id="direct"><figure id="first"/></admonition>
          #{container.sub('BOX', box)}
          <figure id="later"/>
        </clause></sections>
      </metanorma>
    XML
  end

  def iso_figure_numbers(container)
    renderer = render("iso", document: iso_figures(container))
    numbers(renderer, %w[first nested later]).values
  end

  {
    "table cell" => "<table><tbody><tr><td>BOX</td></tr></tbody></table>",
    "definition list" => "<dl><dt>Term</dt><dd>BOX</dd></dl>",
    "quote" => "<quote>BOX</quote>",
    "note" => "<note>BOX</note>",
    "term" => "<terms><term id='entry'>BOX</term></terms>",
    "box" => "<admonition id='outer'>BOX</admonition>",
  }.each do |name, container|
    it "counts a box inside a #{name} before later boxes" do
      renderer = render("un", document: nested_boxes(container))
      offset = name == "box" ? 1 : 0
      expected = (1..3).map { |n| (n + offset).to_s }
      expect(numbers(renderer, %w[in box1 box2]).values).to eq(expected)
    end

    it "keeps ISO figure numbers when a #{name} contains an admonition" do
      expect(iso_figure_numbers(container)).to eq(["1", nil, "2"])
    end
  end

  %w[requirement recommendation amend].each do |tag|
    it "keeps ISO figure numbers with an admonition in <#{tag}> descriptions" do
      container = "<#{tag}><description>BOX</description></#{tag}>"
      expect(iso_figure_numbers(container)).to eq(["1", nil, "2"])
    end

    it "counts boxes in <#{tag}> descriptions", :aggregate_failures do
      document = parse(description_xml.gsub("requirement", tag))
      renderer = render("un", document: document) do |html|
        expect(html).to include(">Box 2</span>", ">Box 2</a>")
      end
      expect(numbers(renderer, %w[inner later]).values).to eq(%w[1 2])
    end
  end

  it "skips an unnumbered annex clause and all under it" do
    expect(numbers(render("un"), %w[skipped under refs h]))
      .to eq("skipped" => nil, "under" => nil, "refs" => "1", "h" => "2")
  end

  it "counts a box under an unnumbered annex clause" do
    expect(numbers(render("un"), %w[underbox box4]))
      .to eq("underbox" => "II.1", "box4" => "II.2")
  end

  it "numbers no paragraph of the bibliography, and its boxes by section" do
    expect(numbers(render("un"), %w[bibclause bibbox clausebox clausebox2]))
      .to eq("bibclause" => nil, "bibbox" => "1", "clausebox" => "1",
             "clausebox2" => "2")
  end

  it "numbers each bibliography box before its nested boxes" do
    inner = '<admonition id="inner"><p>Inside</p></admonition>'
    xml = source("un").sub('<p id="p-clausebox">') { |tag| inner + tag }
    renderer = render("un", document: parse(xml))
    expect(numbers(renderer, %w[bibbox clausebox inner clausebox2]).values)
      .to eq(%w[1 1 2 3])
  end

  it "numbers boxes inside unnumbered normative bibliography sections" do
    document = source("un").sub('id="bib" anchor="bib" normative="false"',
                                'id="bib" anchor="bib" normative="true"')
    renderer = render("un", document: parse(document))
    expect(numbers(renderer, %w[box2 bib bibbox clausebox]))
      .to eq("box2" => "2", "bib" => nil, "bibbox" => "1", "clausebox" => "1")
  end

  it "prints its number over a marker that names the box by its anchor" do
    document = source("un").sub('<admonition id="box1" anchor="box1"',
                                '<admonition id="box1-id" anchor="box1"')
    renderer = render("un", document: parse(document))
    marker = autonum("box1")
    expect(renderer.kaleidl_autonum(marker)).to eq("1")
  end

  def parse(xml)
    Metanorma::Standoc::Document::Root.from_xml(xml)
  end

  it "preserves digits in authored headings and box names" do
    render("un", document: sections) do |html|
      expect(html).to include("Report 2026", "Targets for 2030")
    end
  end

  it "cycles Roman, letter and decimal clause numbers in the body" do
    ids = %w[chapter part leaf third fourth fifth sixth next]
    expect(numbers(render("un", document: sections), ids)).to eq(
      "chapter" => "I", "part" => "A", "leaf" => "1", "third" => "1",
      "fourth" => "I", "fifth" => "A", "sixth" => "1", "next" => "2"
    )
  end

  def deep_clauses
    parse(File.read(File.join(fixtures, "un_deep_clauses.presentation.xml")))
  end

  it "restarts sixth-level clauses under each parent in HTML" do
    render("un", document: deep_clauses) do |html|
      expect(html).to include('class="caption-label">1</span> Body',
                              'class="caption-label">A</span> Annex')
    end
  end

  def clause_paths(ids)
    labeller = render("un", document: deep_clauses).numbering
    ids.map { |id| labeller.label_for_id(id).global_value }
  end

  it "keeps every body ancestor when the clause sequences repeat" do
    expect(clause_paths(%w[c6a c6b c6c c9])).to eq(
      %w[I.A.1.I.A.1 I.A.1.I.B.1 I.A.1.I.B.2 I.A.1.I.B.1.I.A.1],
    )
  end

  it "keeps every annex ancestor when the clause sequences repeat" do
    expect(clause_paths(%w[d6a d6b d6c d9])).to eq(
      %w[I.1.I.A.1.I.A I.1.I.A.1.II.A I.1.I.A.1.II.B I.1.I.A.1.II.A.1.I.A],
    )
  end

  def chapter_with_terms
    parse(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="un">
        <sections>
          <clause id="chapter"><terms id="terms"><term id="a"/><term id="b"/></terms></clause>
        </sections>
      </metanorma>
    XML
  end

  it "numbers terms at the depth of their entries", :aggregate_failures do
    renderer = render("un", document: chapter_with_terms)
    expect(numbers(renderer, %w[chapter terms a b]).values).to eq(%w[I A 1 2])
    expect(renderer.numbering.label_for_id("a").global_value).to eq("I.A.1")
  end

  it "uses a Roman chapter number and continues from an explicit number" do
    xml = source("un").sub('<clause id="one"', '<clause id="one" number="6"')
    expect(numbers(render("un", document: parse(xml)), %w[one two]).values)
      .to eq(%w[VI VII])
  end

  def unnumbered_body_clause
    parse(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="un">
        <sections>
          <clause id="chapter"><clause id="plain" unnumbered="true">
            <clause id="inner"><clause id="leaf"><p id="p">x</p></clause></clause>
          </clause></clause>
        </sections>
      </metanorma>
    XML
  end

  it "numbers the clauses inside an unnumbered body clause" do
    renderer = render("un", document: unnumbered_body_clause)
    expect(numbers(renderer, %w[chapter plain inner leaf]).values)
      .to eq(["I", nil, "1", "1"])
  end

  def hand_numbered_chapter
    xml = File.read(File.join(fixtures, "un_sections.presentation.xml"))
    parse(xml.sub("<clause id='chapter'>", <<~XML))
      <clause id='chapter' number='7a'>
        <fmt-xref-label>Clause <semx element='autonum' source='chapter'>VII</semx></fmt-xref-label>
    XML
  end

  # isodoc's own numbers stay for the clauses when a chapter is numbered by
  # hand; the annex paragraphs still need the annex clauses' positions.
  it "keeps annex paragraph paths beside a hand-numbered chapter",
     :aggregate_failures do
    labeller = render("un", document: hand_numbered_chapter).numbering
    refs = %w[east west].map { |id| labeller.label_for_id(id).global_value }
    expect(refs).to eq(%w[I.1.I.A.1 II.1.1])
    expect(labeller.label_for_id("chapter")).to be_nil
  end

  it "ignores a hand-set number on a paragraph, a subclause or a box" do
    xml = %w[a sub box1].reduce(source("un")) do |text, id|
      text.sub(%( id="#{id}"), %( id="#{id}" number="7a"))
    end
    renderer = render("un", document: parse(xml))
    expect(numbers(renderer, %w[a sub b box1 box2]).values).to eq(%w[1 A 2 1 2])
  end

  it "distinguishes paragraph 1 in two annexes by its full section path" do
    labeller = render("un", document: sections).numbering
    refs = %w[east west].map { |id| labeller.label_for_id(id).global_value }
    expect(refs).to eq(%w[I.1.I.A.1 II.1.1])
  end

  it "shares the annex position with a sole references section" do
    xml = annex_xml.sub(%r{<annex id="A">.*</annex>}m, <<~XML)
      <annex id="A"><references id="refs"><bibitem id="r"/></references></annex>
    XML
    labeller = render("un", document: parse(xml)).numbering
    expect(labeller.label_for_id("refs").global_value).to eq("I.1")
  end

  it "uses the annex parent's position even when its number is explicit" do
    sections.annex.first.clause.first.number = "40"
    render("un", document: sections) do |html|
      expect(html).to include(">paragraph I.1.I.A.1</a>")
    end
  end

  it "updates the full annex path in links and the local number in titles" do
    render("un", document: sections) do |html|
      expect(html).to include(">paragraph I.1.I.A.1</a>",
                              ">paragraph II.1.1</a>", ">report X.9.8</a>",
                              'class="caption-label">1</span>')
    end
  end

  def autonum(source)
    Metanorma::Document::Components::Inline::SemxElement
      .new(element_attr: "autonum", source: source)
  end

  it "updates plain UN headings, box captions and cross-references" do
    render("un") do |html|
      expect(html).to include('class="caption-label">1<span', "Box 2</span>",
                              ">paragraph 1</a>", ">Box 2</a>",
                              ">report 90</a>")
    end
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

  def render_with_profile(renderer)
    renderer.generate_full_document(
      parse(source("un")),
      theme: Metanorma::Html::Theme.load("iso"),
      labeller_profile: File.join(fixtures, "un_label_style.lml"),
    )
  end

  it "applies the same conventions to a profile the caller passes" do
    renderer = render("un")
    render_with_profile(renderer)
    expect(numbers(renderer, %w[a box1])).to eq("a" => "1", "box1" => "1")
  end

  it "prints an annex box's whole number over another presentation number" do
    expect(numbers(render("un"), %w[box4])).to eq("box4" => "II.2")
  end

  it "keeps isodoc's numbers for a profile with no paragraph or box" do
    profile = File.expand_path("../../../data/label_profiles/" \
                               "iso_label_style.lml", __dir__)
    expect(numbers(render("un", profile: profile), %w[a box1 bibbox two]))
      .to eq("a" => nil, "box1" => nil, "bibbox" => nil, "two" => "2")
  end

  it "keeps another flavor's clauses and admonitions as they were" do
    profile = File.join(fixtures, "un_label_style.lml")
    expect(numbers(render("itu", profile: profile), %w[a d box1]))
      .to eq("a" => "A", "d" => nil, "box1" => nil)
  end
end
