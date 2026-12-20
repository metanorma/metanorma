# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/labeller"

RSpec.describe Metanorma::Html::Labeller do
  subject(:labeller) { described_class.new(profile, root: root) }

  let(:profile) do
    File.expand_path("../../fixtures/ladl/label_style.lml", __dir__)
  end

  let(:components) { Metanorma::Document::Components }
  let(:standoc_sections) { Metanorma::Standoc::Document::Sections }

  let(:sec1) do
    components::Sections::HierarchicalSection.new(
      id: "sec1",
      subsections: [
        components::Sections::HierarchicalSection.new(id: "sec1a"),
      ],
    )
  end
  let(:annex) do
    standoc_sections::AnnexSection.new(id: "ax")
  end
  # The standoc document root: the Sections container is TRANSPARENT
  # (its clauses flatten into the root's document scope); the annex
  # collection holds annexes.
  let(:root) do
    Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [sec1]),
      annex: [annex],
    )
  end

  it "labels clauses hierarchically" do
    expect(labeller.local_for(sec1)).to eq("1")
    expect(labeller.local_for(sec1.subsections.first)).to eq("1.1")
  end

  it "labels annexes through the annex context" do
    expect(labeller.local_for(annex)).to eq("Annex A")
  end

  it "exposes global cross-reference labels" do
    expect(labeller.global_for(sec1)).to eq("Clause 1")
  end

  it "uses an element's hand-set number as written" do
    clause = standoc_sections::ClauseSection.new(id: "c", number: "3bis")
    doc = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [clause]),
    )
    expect(described_class.new(profile, root: doc).local_for(clause)).to eq("3bis")
  end

  # isodoc writes an explicit branch-number whole inside the autonum
  # marker ("1.1"); the substitution must print the rendered local label
  # rather than the leaf sequence segment ("1").
  it "substitutes the rendered local label for an explicit branch-number" do
    child = standoc_sections::ClauseSection.from_xml(<<~XML)
      <clause id="c">
        <fmt-xref-label><semx element="autonum" source="c">1.1</semx></fmt-xref-label>
      </clause>
    XML
    parent = standoc_sections::ClauseSection.new(id: "p", clause: [child])
    doc = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [parent]),
    )
    labeller = described_class.new(profile, root: doc)
    expect(labeller.local_for(child)).to eq("1.1")
    expect(labeller.number_for_id("c")).to eq("1.1")
  end

  it "substitutes the sequence segment for an ordinary autonum marker" do
    child = standoc_sections::ClauseSection.from_xml(<<~XML)
      <clause id="c">
        <fmt-xref-label><semx element="autonum" source="c">1</semx></fmt-xref-label>
      </clause>
    XML
    parent = standoc_sections::ClauseSection.new(id: "p", clause: [child])
    doc = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [parent]),
    )
    labeller = described_class.new(profile, root: doc)
    expect(labeller.number_for_id("c")).to eq("1")
  end

  it "numbers a units note only where the flavor's isodoc does" do
    figure = components::AncillaryBlocks::FigureBlock.from_xml(<<~XML)
      <figure id="f"><note id="u" type="units"><p>Unit: mm</p></note>
        <note id="n"><p>A note.</p></note></figure>
    XML
    doc = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(
        clause: [standoc_sections::ClauseSection.new(id: "c", figures: [figure])],
      ),
    )
    iso_profile = File.expand_path("../../../data/label_profiles/iso_label_style.lml", __dir__)
    numbers = lambda do |flavor|
      units = Metanorma::Html::LabelProfile.units_notes?(flavor)
      labeller = described_class.new(iso_profile, root: doc, units_notes: units)
      %w[u n].map { |id| labeller.number_for_id(id) }
    end

    expect(numbers.("jis")).to eq([nil, "1"])
    expect(numbers.("ogc")).to eq(%w[1 2])
  end

  it "returns nil for unknown elements" do
    expect(labeller.local_for(components::Sections::BasicSection.new)).to be_nil
  end

  # The document-control (revision-history) clause is outside the
  # numbered flow: deposits render it unnumbered or omit it entirely.
  it "does not number the document-control revision clause" do
    revision = standoc_sections::ClauseSection.new(
      id: "rev", type: "revision",
      title: components::TextElements::TextElement.new(content: "Document revision")
    )
    clause = standoc_sections::ClauseSection.new(id: "c1")
    body = standoc_sections::Sections.new(clause: [revision, clause])
    root = Metanorma::Standoc::Document::Root.new(sections: body)
    labeller = described_class.new(profile, root: root)
    expect(labeller.local_for(revision)).to be_nil
    expect(labeller.local_for(clause)).to eq("1")
  end

  # Flavor convention: IALA guideline deposits number the preface
  # introduction as the first body clause; ISO/IEC deposits leave it
  # unnumbered (the default).
  it "numbers the preface introduction only when the convention declares it" do
    introduction = standoc_sections::Introduction.new(id: "intro")
    preface = standoc_sections::Preface.new(introduction: introduction)
    clause = standoc_sections::ClauseSection.new(id: "c1")
    root = Metanorma::Standoc::Document::Root.new(
      preface: preface,
      sections: standoc_sections::Sections.new(clause: [clause]),
    )
    unlabeled = described_class.new(profile, root: root)
    expect(unlabeled.local_for(introduction)).to be_nil
    expect(unlabeled.local_for(clause)).to eq("1")

    numbered = described_class.new(profile, root: root,
                                            numbered_preface_introduction: true)
    expect(numbered.local_for(introduction)).to eq("1")
    expect(numbered.local_for(clause)).to eq("2")
  end

  it "numbers an introduction's subclauses under clause 0" do
    subclauses = %w[i1 i2].map do |id|
      standoc_sections::ClauseSection.new(id: id)
    end
    introduction = standoc_sections::Introduction.new(id: "intro",
                                                      subsection: subclauses)
    clause = standoc_sections::ClauseSection.new(id: "c1")
    root = Metanorma::Standoc::Document::Root.new(
      preface: standoc_sections::Preface.new(introduction: introduction),
      sections: standoc_sections::Sections.new(clause: [clause]),
    )
    labeller = described_class.new(profile, root: root)
    expect(subclauses.map { |c| labeller.local_for(c) }).to eq(%w[0.1 0.2])
    expect(labeller.local_for(introduction)).to be_nil
    expect(labeller.local_for(clause)).to eq("1")
  end

  it "finds a label by the element's id or its anchor" do
    clause = standoc_sections::ClauseSection.new(id: "_c1", anchor: "scope")
    root = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [clause]),
    )
    labeller = described_class.new(profile, root: root)
    expect(labeller.label_for_id("scope").value).to eq("1")
    expect(labeller.label_for_id("_c1")).to be(labeller.label_for_id("scope"))
  end

  # Terms number as subclauses of their terms clause; the normative
  # references number in display order; the informative bibliography
  # and clauses marked unnumbered do not number.
  it "numbers terms, normative references and display order like isodoc" do
    terms = standoc_sections::TermsSection.new(
      id: "terms", displayorder: 3,
      terms: [Metanorma::Standoc::Document::Terms::Term.new(id: "t1")]
    )
    scope = standoc_sections::ClauseSection.new(id: "scope", displayorder: 1)
    hidden = standoc_sections::ClauseSection.new(id: "x", unnumbered: "true",
                                                 displayorder: 4)
    norm = standoc_sections::StandardReferencesSection.new(
      id: "norm", normative: "true", displayorder: 2,
    )
    biblio = standoc_sections::StandardReferencesSection.new(
      id: "bib", normative: "false", displayorder: 5,
    )
    root = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [scope, hidden],
                                               terms: [terms]),
      bibliography: standoc_sections::BibliographySection.new(
        references: [norm, biblio],
      ),
    )
    labeller = described_class.new(profile, root: root)
    numbers = %w[scope norm terms t1 x bib].map { |id| labeller.number_for_id(id) }
    expect(numbers).to eq(["1", "2", "3", "1", nil, nil])
    expect(labeller.label_for_id("t1").value).to eq("3.1")
  end

  # A nested annex is a clause of its annex; a references section
  # inside a clause numbers as its subclause; a note inside a paragraph
  # is still numbered.
  it "numbers nested annexes, nested references and notes in paragraphs" do
    inner = standoc_sections::AnnexSection.new(id: "ax1")
    outer = standoc_sections::AnnexSection.new(id: "ax", appendix: [inner])
    refs = standoc_sections::StandardReferencesSection.new(id: "refs",
                                                           normative: "false")
    note = components::Blocks::NoteBlock.new(id: "n1")
    para = components::Paragraphs::ParagraphBlock.new(id: "p1", note: [note])
    clause = standoc_sections::ClauseSection.new(
      id: "c1", paragraphs: [para], references: [refs],
    )
    root = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [clause]),
      annex: [outer],
    )
    iso_profile = File.expand_path(
      "../../../data/label_profiles/iso_label_style.lml", __dir__
    )
    labeller = described_class.new(iso_profile, root: root)
    numbers = %w[ax ax1 refs n1].map { |id| labeller.number_for_id(id) }
    expect(numbers).to eq(%w[A 1 1 1])
  end

  it "restarts JIS ordered list references in each subclause" do
    list = ->(id) { components::Lists::OrderedList.new(id: id) }
    first = standoc_sections::ClauseSection.new(id: "s1", ordered_lists: [list.("a")])
    second = standoc_sections::ClauseSection.new(
      id: "s2", ordered_lists: [list.("b"), list.("c")],
    )
    clause = standoc_sections::ClauseSection.new(id: "top", clause: [first, second])
    doc = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [clause]),
    )
    jis = described_class.new(Metanorma::Html::LabelProfile.path_for("jis"), root: doc)

    expect(%w[a b c].map { |id| jis.number_for_id(id) }).to eq(%w[1 1 2])
  end

  context "with JIS lists in term definitions" do
    let(:profile) { Metanorma::Html::LabelProfile.path_for("jis") }
    let(:terms) do
      note_suffixes = %w[a b]
      standoc_sections::TermsSection.new(
        id: "terms",
        terms: %w[1 2].map do |number|
          Metanorma::Standoc::Document::Terms::Term.new(
            id: "t#{number}",
            definition: [Metanorma::Standoc::Document::Terms::TermDefinition.new(
              ol: [components::Lists::OrderedList.new(id: "L#{number}")],
            )],
            note: note_suffixes.map do |suffix|
              Metanorma::Standoc::Document::Terms::TermNote.new(id: "n#{number}#{suffix}")
            end,
          )
        end,
      )
    end

    context "with a top-level terms section" do
      let(:root) { standoc_sections::Sections.new(terms: [terms]) }

      it "shares the list counter across terms while numbering each term" do
        expect(%w[L1 L2].map { |id| labeller.number_for_id(id) }).to eq(%w[1 2])
        expect(terms.terms.map { |term| labeller.local_for(term) }).to eq(%w[1.1 1.2])
      end

      it "keeps note counters scoped to each term" do
        expect(%w[n1a n1b n2a n2b].map { |id| labeller.number_for_id(id) }).to eq(%w[1 2 1 2])
      end
    end

    context "with a terms section nested in a clause" do
      let(:root) do
        clause = standoc_sections::ClauseSection.new(
          id: "clause", terms: [terms],
          ordered_lists: [components::Lists::OrderedList.new(id: "outer")]
        )
        standoc_sections::Sections.new(clause: [clause])
      end

      it "starts a section counter and shares it across terms" do
        expect(%w[outer L1 L2].map { |id| labeller.number_for_id(id) }).to eq(%w[1 1 2])
        expect(terms.terms.map { |term| labeller.local_for(term) }).to eq(%w[1.1.1 1.1.2])
      end
    end
  end

  it "numbers source code outside an example as a figure unless the flavor narrows it" do
    blocks = components::AncillaryBlocks
    example = blocks::ExampleBlock.new(id: "ex", sourcecode: [blocks::SourcecodeBlock.new(id: "src_in")])
    code = standoc_sections::ClauseSection.new(
      id: "c1", sourcecode_blocks: [blocks::SourcecodeBlock.new(id: "src")], examples: [example],
    )
    figure = standoc_sections::ClauseSection.new(id: "c2", figures: [blocks::FigureBlock.new(id: "fig")])
    root = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [code, figure]),
    )
    iso_profile = File.expand_path("../../../data/label_profiles/iso_label_style.lml", __dir__)
    numbers = lambda do |sourcecode_figures|
      labeller = described_class.new(iso_profile, root: root, sourcecode_figures: sourcecode_figures)
      %w[src src_in fig].map { |id| labeller.number_for_id(id) }
    end

    expect(numbers.(true)).to eq(["1", nil, "2"])
    expect(numbers.(false)).to eq([nil, nil, "1"])
  end

  it "numbers a figure nested in another figure as its subfigure, like isodoc" do
    blocks = components::AncillaryBlocks
    inner = blocks::FigureBlock.new(id: "inner")
    note = components::Blocks::NoteBlock.new(id: "n", figure: [inner])
    outer = blocks::FigureBlock.new(id: "outer", note: [note])
    clause = standoc_sections::ClauseSection.new(
      id: "c1", figures: [outer, blocks::FigureBlock.new(id: "next")],
    )
    root = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [clause]),
    )
    iso_profile = File.expand_path("../../../data/label_profiles/iso_label_style.lml", __dir__)
    labeller = described_class.new(iso_profile, root: root)

    expect(%w[outer inner next].map { |id| labeller.number_for_id(id) })
      .to eq(%w[1 a 2])
  end

  it "leaves a figure inside a note unnumbered when the flavor skips it (plateau)" do
    blocks = components::AncillaryBlocks
    note = components::Blocks::NoteBlock.new(id: "n", figure: [blocks::FigureBlock.new(id: "in_note")])
    clause = standoc_sections::ClauseSection.new(
      id: "c1", notes: [note], figures: [blocks::FigureBlock.new(id: "fig")],
    )
    root = Metanorma::Standoc::Document::Root.new(
      sections: standoc_sections::Sections.new(clause: [clause]),
    )
    iso_profile = File.expand_path("../../../data/label_profiles/iso_label_style.lml", __dir__)
    numbers = lambda do |figures_in_blocks|
      labeller = described_class.new(iso_profile, root: root, figures_in_blocks: figures_in_blocks)
      %w[in_note fig].map { |id| labeller.number_for_id(id) }
    end

    expect(numbers.(true)).to eq(%w[2 1])
    expect(numbers.(false)).to eq([nil, "1"])
  end

  it "scopes a preface section by the profile context named after it" do
    table = ->(id) { components::Tables::TableBlock.new(id: id) }
    summary = standoc_sections::ContentSection.new(id: "es", tables: [table.("es_t")])
    foreword = standoc_sections::ContentSection.new(id: "fw", tables: [table.("fw_t")])
    clause = standoc_sections::ClauseSection.new(
      id: "c1", tables: [table.("t1")],
      recommendation: [components::Blocks::RecommendationModel.new(id: "r1")]
    )
    root = Metanorma::Standoc::Document::Root.new(
      preface: standoc_sections::Preface.new(foreword: foreword, executivesummary: summary),
      sections: standoc_sections::Sections.new(clause: [clause]),
    )
    profile = File.expand_path("../../fixtures/ladl/preface_context_label_style.lml", __dir__)
    labeller = described_class.new(profile, root: root)

    expect(%w[es_t fw_t t1 r1].map { |id| labeller.label_for_id(id)&.value })
      .to eq(["Table ES-1", "Table 1", "Table 2", "Recommendation 1"])
  end
end

RSpec.describe Metanorma::Html::BaseRenderer do
  subject(:renderer) { described_class.new }

  let(:profile) do
    File.expand_path("../../fixtures/ladl/label_style.lml", __dir__)
  end

  let(:components) { Metanorma::Document::Components }

  def titled_section(id, title_text)
    components::Sections::HierarchicalSection.new(
      id: id,
      title: components::TextElements::TextElement.new(content: title_text),
    )
  end

  it "prefixes unnumbered titles with the labeller label" do
    section = titled_section("sec1", "Normative references")
    root = Metanorma::Standoc::Document::Sections::Sections.new(clause: [section])
    renderer.labeller = Metanorma::Html::Labeller.new(profile, root: root)
    expect(renderer.prefix_labeller_label(section, "Normative references"))
      .to eq("1 Normative references")
  end

  it "does not double-prefix already-numbered titles" do
    section = titled_section("sec1", "1 Normative references")
    root = Metanorma::Standoc::Document::Sections::Sections.new(clause: [section])
    renderer.labeller = Metanorma::Html::Labeller.new(profile, root: root)
    expect(renderer.prefix_labeller_label(section, "1 Normative references"))
      .to eq("1 Normative references")
  end

  it "leaves text untouched when no labeller is configured" do
    section = titled_section("sec1", "Normative references")
    expect(renderer.prefix_labeller_label(section, "Normative references"))
      .to eq("Normative references")
  end
end
