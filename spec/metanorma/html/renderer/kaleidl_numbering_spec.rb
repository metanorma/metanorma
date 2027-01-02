# frozen_string_literal: true

require "spec_helper"

# The printed numbers come from kaleidl: every number isodoc wrote into
# an autonum marker (titles, captions, cross-references, the contents
# list) is replaced by the number the LADL profile assigns. The invented
# fixture carries deliberately wrong isodoc numbers (2.7, Table 5,
# Figure 4) so the swap is visible.
RSpec.describe "kaleidl numbering in the HTML renderer" do
  let(:fixtures) { File.expand_path("../../../fixtures", __dir__) }
  let(:xml) { File.join(fixtures, "label_parity/invented.presentation.xml") }
  let(:iso_profile) do
    File.expand_path("../../../../data/label_profiles/iso_label_style.lml", __dir__)
  end
  let(:document) { parse("standoc", xml) }

  def parse(flavor, path)
    Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class(flavor).from_xml(File.read(path))
  end

  context "with a numbering profile" do
    subject(:html) do
      Metanorma::Html::Generator.generate(document, labeller_profile: iso_profile)
    end

    it "prints kaleidl's numbers in headings, captions and cross-references" do
      expect(html).to include(">2<span class=\"number-delim\">.</span>1</span>")
      expect(html).not_to include(">7</span>")
      expect(html).to include("Table</span> 1</span>")
      expect(html).to include("Figure</span> 1</span>")
      expect(html).not_to match(%r{(Table|Figure)</span> [45]</span>})
    end

    it "keeps the annex letter of a caption marked as one whole number" do
      marker = '<semx element="autonum" source="fig">4</semx>'
      whole = '<semx element="autonum" source="fig">' \
              '<semx element="autonum" source="annex">A</semx>' \
              "<span class=\"fmt-autonum-delim\">-</span>#{marker}</semx>"
      root = Metanorma::Standoc::Document::Root
        .from_xml(File.read(xml).sub(marker, whole))
      html = Metanorma::Html::Generator.generate(root, labeller_profile: iso_profile)

      expect(Nokogiri::HTML(html).at_css("#fig .caption-label").text
        .tr("\u00a0", " ")).to eq("Figure A-1")
    end

    it "does not number a figure duplicated inside a semx clone" do
      source = File.read(xml).sub("<figure id=\"fig\"", <<~XML)
        <p id="pclone">Copy:<semx element="definition" source="fig-copy"><figure id="fig-clone" anchor="fig-clone" autonum="4"><name id="fn-clone">Shapes copy</name><fmt-name id="ffn-clone"><span class="fmt-caption-label"><span class="fmt-element-name">Figure</span> <semx element="autonum" source="fig-clone">4</semx></span><span class="fmt-caption-delim"> — </span><semx element="name" source="fn-clone">Shapes copy</semx></fmt-name><fmt-xref-label><span class="fmt-element-name">Figure</span> <semx element="autonum" source="fig-clone">4</semx></fmt-xref-label><pre id="pre2">shape copy</pre></figure></semx></p>
        <figure id="fig"
      XML
      clone_doc = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
        .flavor_class("standoc").from_xml(source)
      clone_html = Metanorma::Html::Generator.generate(clone_doc,
                                                        labeller_profile: iso_profile)
      expect(clone_html).to include("Figure</span> 1</span>")
      expect(clone_html).not_to include("Figure</span> 2</span>")
    end
  end

  # The Labeller rescopes a profile whose style is JisLabelStyle before
  # labelling; the real one ships in metanorma-jis, so this renames ISO's.
  it "rescopes a JIS profile and prints kaleidl's numbers with it" do
    Dir.mktmpdir do |dir|
      profile = File.join(dir, "jis_label_style.lml")
      File.write(profile, File.read(iso_profile)
        .sub("instance ISOIECLabelStyle", "instance JisLabelStyle"))
      html = Metanorma::Html::Generator.generate(document,
                                                 labeller_profile: profile)
      expect(html).to include("Figure</span> 1</span>")
    end
  end

  # The profile cannot count on from a number like "A.5", nor count figures
  # of a class apart, so those keep isodoc's numbers and the others do not.
  # The fixture's isodoc numbers are 7, Table 5 and Figure 4.
  context "with numbers the author set by hand" do
    def numbers(from, to)
      source = File.read(xml)
      raise "no #{from}" unless source.include?(from)

      root = Metanorma::Standoc::Document::Root.from_xml(source.sub(from, to))
      labeller = Metanorma::Html::Labeller.new(iso_profile, root: root)
      %w[_general sub tbl fig].map { |id| labeller.number_for_id(id) }
    end

    {
      '<clause id="sub" branch-number="7.2.1.5"' => [nil, nil, "1", "1"],
      '<clause id="sub" number="A.5"' => [nil, nil, "1", "1"],
      '<clause id="sub" number="7"' => %w[2 7 1 1],
      '<table id="tbl" number="A.5"' => ["2", "1", nil, "1"],
      '<table id="tbl" number="5"' => %w[2 1 5 1],
      '<table id="tbl" subsequence="x"' => ["2", "1", nil, "1"],
      '<figure id="fig" class="diagram"' => ["2", "1", "1", nil],
      '<figure id="fig" class="pseudocode"' => %w[2 1 1 1],
    }.each do |tag, expected|
      it "gives #{expected.inspect} for #{tag}" do
        expect(numbers(tag[/\A<\w+ id="\w+"/], tag)).to eq(expected)
      end
    end

    it "leaves a subfigure of a class of its own out of the subfigures" do
      sub = '<figure id="d" class="diagram"/><figure id="s"/><pre id="pre1">'
      source = File.read(xml).sub('<pre id="pre1">', sub)
      root = Metanorma::Standoc::Document::Root.from_xml(source)
      labeller = Metanorma::Html::Labeller.new(iso_profile, root: root)
      expect(%w[d s].map { |id| labeller.number_for_id(id) }).to eq([nil, "a"])
    end

    def table_with_subsequence
      table = '<table id="tbl" subsequence="x"'
      source = File.read(xml).sub('<table id="tbl"', table)
      Metanorma::Standoc::Document::Root.from_xml(source)
    end

    it "prints isodoc's number where the profile gives none" do
      html = Metanorma::Html::Generator.generate(
        table_with_subsequence, labeller_profile: iso_profile
      )
      expect(html).to include("Table</span> 5</span>", "Figure</span> 1</span>")
    end
  end

  def generic_labeller(root)
    Metanorma::Html::Labeller.new(
      Metanorma::Html::LabelProfile.path_for("generic"), root: root
    )
  end

  def generic_numbers(root, ids)
    labeller = generic_labeller(root)
    ids.to_h { |id| [id, labeller.number_for_id(id)] }
  end

  def section_root(clauses)
    source = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" flavor="generic">
        <sections>#{clauses}</sections>
      </metanorma>
    XML
    Metanorma::Standoc::Document::Root.from_xml(source)
  end

  # isodoc's own numbers for these documents, read from its presentation XML.
  {
    "formulas and listings inside a warning and after it" => [
      '<admonition type="warning"><formula id="foa"/>' \
      '<sourcecode id="srca"/></admonition>' \
      '<formula id="fob"/><sourcecode id="figb"/>',
      { "foa" => "1", "srca" => "1", "fob" => "2", "figb" => "2" },
    ],
    "a quoted listing before another listing" => [
      '<quote><sourcecode id="srca"/></quote><sourcecode id="figb"/>',
      { "srca" => "1", "figb" => "2" },
    ],
    "a quoted figure before a body figure" => [
      '<quote><figure id="quoted"/></quote><figure id="body"/>',
      { "quoted" => "1", "body" => "2" },
    ],
    "a formula in a requirement in the document sequence" => [
      '<formula id="f1"/><requirement id="r"><description>' \
      '<formula anchor="fr" original-id="fr"/></description>' \
      '<fmt-provision><div><semx element="description">' \
      '<formula id="fr"/></semx></div></fmt-provision></requirement>' \
      '<formula id="f2"/>',
      { "f1" => "1", "fr" => "2", "f2" => "3" },
    ],
    "a table inside a warning before another table" => [
      '<admonition type="warning"><table id="admt"/></admonition>' \
      '<table id="lastt"/>',
      { "admt" => "1", "lastt" => "2" },
    ],
    "a nested requirement's note before the outer note" => [
      '<requirement id="ra"><requirement id="rb"><description>' \
      '<note id="rbn"/></description></requirement>' \
      '<description><note id="ran"/></description></requirement>',
      { "rbn" => "1", "ran" => "2" },
    ],
    "notes in each provision from its own starting point" => [
      '<requirement id="a"><description><note id="first"/></description>' \
      '<requirement id="b"><description><note id="inner"/></description>' \
      '</requirement><description><note id="last"/></description>' \
      "</requirement>",
      { "first" => "1", "inner" => "1", "last" => "3" },
    ],
    "examples across nested requirements in one sequence" => [
      '<requirement id="a"><example id="first"/>' \
      '<requirement id="b"><example id="inner"/></requirement>' \
      '<example id="last"/></requirement>' \
      '<requirement id="c"><example id="next"/></requirement>',
      { "first" => "1", "inner" => "2", "last" => "3", "next" => "1" },
    ],
    "a note in a nested requirement's list before an outer note" => [
      '<requirement id="a"><requirement id="b"><description>' \
      '<ul><li><note id="inner"/></li></ul></description></requirement>' \
      '<description><note id="last"/></description></requirement>',
      { "inner" => "1", "last" => "2" },
    ],
    "table and figure notes in the provision's note sequence" => [
      '<requirement id="a"><description><note id="first"/>' \
      '<table id="t"><note id="tn"/></table>' \
      '<figure id="f"><note id="fn"/></figure>' \
      '<note id="last"/></description></requirement>' \
      '<figure id="outside"><note id="separate"/></figure>',
      { "first" => "1", "tn" => "2", "fn" => "3", "last" => "4",
        "separate" => "1", "t" => "1", "f" => "1", "outside" => "2" },
    ],
    "asset notes once per enclosing provision through a list" => [
      '<recommendation id="a"><description><note id="first"/></description>' \
      '<permission id="b"><description><ul><li>' \
      '<table unnumbered="true"><note id="tn"/></table>' \
      '<figure id="f"><note id="fn"/></figure></li></ul>' \
      '<note id="inner"/></description></permission>' \
      '<description><note id="last"/></description></recommendation>',
      { "first" => "1", "tn" => "1", "fn" => "2", "inner" => "3",
        "last" => "5" },
    ],
    "notes and examples through three levels of provisions only once" => [
      '<requirement id="a"><example id="first"/><recommendation id="b">' \
      '<permission id="c"><description><ol><li><note id="deep"/>' \
      '<example id="nested"/></li></ol></description></permission>' \
      '<description><note id="middle"/></description></recommendation>' \
      '<description><note id="last"/></description><example id="final"/>' \
      "</requirement>",
      { "deep" => "1", "middle" => "2", "last" => "3",
        "first" => "1", "nested" => "2", "final" => "3" },
    ],
    "source code inside an unnumbered example" => [
      '<example unnumbered="true"><sourcecode id="code"/></example>' \
      '<figure id="g"/>',
      { "code" => nil, "g" => "1" },
    ],
    "an unnumbered note between two numbered notes" => [
      '<note id="n1"/><note id="u" unnumbered="true"/><note id="n2"/>',
      { "n1" => "1", "u" => nil, "n2" => "2" },
    ],
    "a numbered listing inside a figure" => [
      '<figure id="g"><sourcecode id="code" number="7"/>' \
      '<figure id="s"/></figure>',
      { "g" => "1", "code" => "1", "s" => "2" },
    ],
    "a formula inside a figure of a class of its own" => [
      '<figure id="d" class="diagram"><dl id="l"><dt>a</dt><dd>' \
      '<formula id="f1"/></dd></dl></figure><formula id="f2"/>',
      { "d" => nil, "f1" => "1", "f2" => "2" },
    ],
    "notes on both sides of an unnumbered table" => [
      '<note id="n1"/><table id="t" unnumbered="true">' \
      '<note id="t1"/><note id="t2"/></table><note id="n2"/>',
      { "n1" => "1", "t" => nil, "t1" => "1", "t2" => "2", "n2" => "2" },
    ],
    "a subfigure of an unnumbered figure" => [
      '<figure id="u" unnumbered="true"><figure id="s"/></figure>' \
      '<figure id="g"/>',
      { "u" => nil, "s" => nil, "g" => "1" },
    ],
    "subfigures at different depths, one of them unnumbered" => [
      '<figure id="g"><figure id="s1"><figure id="s2"/></figure>' \
      '<figure id="s3" unnumbered="true"/><figure id="s4"/></figure>',
      { "g" => "1", "s1" => "1", "s2" => "2", "s3" => nil, "s4" => "4" },
    ],
  }.each do |content, (blocks, numbers)|
    it "counts #{content} as isodoc does" do
      root = section_root(%(<clause id="c">#{blocks}</clause>))
      expect(generic_numbers(root, numbers.keys)).to eq(numbers)
    end
  end

  def term_and_following_clause(content, following)
    section_root(<<~XML)
      <terms id="terms"><term id="speed">#{content}</term></terms>
      <clause id="after">#{following}</clause>
    XML
  end

  def definition_with_formula
    <<~XML
      <definition id="d"><verbal-definition>
        <formula anchor="ft" original-id="ft"/>
      </verbal-definition></definition>
      <fmt-definition><semx element="definition" source="d">
        <formula id="ft" anchor="ft"/>
      </semx></fmt-definition>
    XML
  end

  it "counts a formula in both forms of a term definition only once" do
    root = term_and_following_clause(definition_with_formula,
                                     '<formula id="fb"/>')
    expect(generic_numbers(root, %w[ft fb])).to eq("ft" => "1", "fb" => "2")
  end

  %w[termnote termexample].product(%w[formula table figure sourcecode])
    .each do |container, block|
    it "counts #{block} blocks in a #{container} in document order" do
      pair = %(<#{block} id="a"/><#{block} id="b"/>)
      content = "<#{container}>#{pair}</#{container}>"
      root = term_and_following_clause(content, %(<#{block} id="later"/>))
      expect(generic_numbers(root, %w[a b later]))
        .to eq("a" => "1", "b" => "2", "later" => "3")
    end
  end

  def term_note_with_listing
    content = <<~XML
      <termnote id="tn"><p>Illustrations</p>
        <sourcecode id="listing"><body>code</body></sourcecode>
        <figure id="sketch"><pre>sketch</pre></figure>
      </termnote>
    XML
    term_and_following_clause(content, '<figure id="last"/>')
  end

  it "prints a term note's listing before the figure numbered after it" do
    root = term_note_with_listing
    root.type = "presentation"
    html = Nokogiri::HTML(Metanorma::Html::Generator.generate(root))
    expect(html.css("#tn figure").map { |node| node["id"] })
      .to eq(%w[listing sketch])
  end

  def annex_with_nested_tables
    source = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" flavor="generic">
        <sections/><annex id="ann" autonum="A">
          <table id="outer"><tbody><tr><td>
            <table id="inner"><tbody><tr><td>Cell</td></tr></tbody></table>
          </td></tr></tbody></table>
          <table id="later"/>
        </annex>
      </metanorma>
    XML
    Metanorma::Standoc::Document::Root.from_xml(source)
  end

  it "counts nested annex tables in the annex sequence" do
    labels = generic_labeller(annex_with_nested_tables)
    expect(%w[outer inner later].map { |id| labels.label_for_id(id)&.value })
      .to eq(["Table A.1", "Table A.2", "Table A.3"])
  end

  %w[number="5" subsequence="x"].each do |override|
    it "keeps the presentation sequence for subfigures with #{override}" do
      children = %(<figure id="s" #{override}/><figure id="t"/>)
      source = File.read(xml).sub('<pre id="pre1">') { |tag| children + tag }
      root = Metanorma::Standoc::Document::Root.from_xml(source)
      expect(generic_numbers(root, %w[s t])).to eq("s" => nil, "t" => nil)
    end
  end

  def document_with_unnumbered_annex_clause
    source = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" flavor="generic">
        <sections/><annex id="a" autonum="A">
          <clause id="aa"/>
          <clause id="ab" unnumbered="true"><clause id="abb"/></clause>
          <clause id="ac"><clause id="ad"/></clause>
        </annex>
      </metanorma>
    XML
    Metanorma::Standoc::Document::Root.from_xml(source)
  end

  it "skips an unnumbered annex clause and its descendants" do
    labels = generic_labeller(document_with_unnumbered_annex_clause)
    expect(%w[aa ab abb ac ad].map { |id| labels.label_for_id(id)&.value })
      .to eq(["A.1", nil, nil, "A.2", "A.2.1"])
  end

  it "does not count a clause inside an unnumbered one" do
    nested = '<clause id="u" unnumbered="true"><clause id="u1"/></clause>'
    root = section_root(%(<clause id="a">#{nested}<clause id="a1"/></clause>))
    labels = Metanorma::Html::Labeller.new(iso_profile, root: root)
    expect(%w[a u u1 a1].map { |id| labels.number_for_id(id) })
      .to eq(["1", nil, nil, "1"])
  end

  context "with a flavor that falls back to isodoc's numbers" do
    subject(:html) { Metanorma::Html::Generator.generate(document) }

    it "prints isodoc's numbers" do
      expect(Metanorma::Html::LabelProfile.kaleidl?("standoc")).to be(false)
      expect(html).to include("Table</span> 5</span>")
      expect(html).to include("Figure</span> 4</span>")
    end

    it "uses kaleidl for bsh once its mixed-join profile is available" do
      expect(Metanorma::Html::LabelProfile.kaleidl?("bsh")).to be(true)
    end
  end

  # PLATEAU documents ride the JIS model, so the flavor table resolves a
  # JIS document to plateau once metanorma-plateau is loaded; the numbering
  # flavor is the one the document declares.
  def parse_declaring(flavor)
    declared = File.read(xml).sub('flavor="standoc"', %(flavor="#{flavor}"))
    Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("jis").from_xml(declared)
  end

  # isodoc's JIS figure numbers start at 2 when the document lists its
  # participants, so JIS prints kaleidl's.
  it "prints kaleidl's numbers for a JIS document" do
    skip "metanorma-jis is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-jis")
    html = Metanorma::Html::Generator.generate(parse_declaring("jis"))
    expect(html).to include("Figure</span> 1</span>")
    expect(html).not_to include("Figure</span> 4</span>")
  end

  # PLATEAU restarts table and figure numbers in each chapter ("Table 4-1"),
  # which the PLATEAU profile does not, so a PLATEAU document keeps isodoc's.
  it "keeps isodoc's numbers for a PLATEAU document" do
    skip "metanorma-plateau is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-jis") &&
        LegacySpecSandbox.flavour_in_bundle?("metanorma-plateau")
    html = Metanorma::Html::Generator.generate(parse_declaring("plateau"))
    expect(html).to include("Figure</span> 4</span>")
    expect(html).not_to include("Figure</span> 1</span>")
  end

  it "loads the flavor's own profile when the flavor prints kaleidl's numbers" do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
    iso = parse("iso", File.join(fixtures, "iso/is/document-en.presentation.xml"))
    renderer = Metanorma::Html::Generator.renderer_for(iso).new
    renderer.generate_body(iso)
    expect(renderer.numbering).to be_a(Metanorma::Html::Labeller)
    expect(renderer.kaleidl_number("AnnexB")).to eq("B")
  end

  # Taste documents declare their base flavor and share its model; only the
  # publisher abbreviation on bibdata names the taste.
  def taste_registry(base, taste, abbreviation)
    root = "Metanorma::Standoc::Document::Root"
    Metanorma::Core::FlavorRegistry.new
      .register(Metanorma::Core::Flavor.new(name: base, model_root: root))
      .register(Metanorma::Core::Flavor.new(name: taste, base_flavor: base,
                                            model_root: root,
                                            publisher_abbr: abbreviation))
  end

  def taste_document(declared, abbreviation)
    publisher = '<contributor><role type="author"/><organization>' \
                "<name>X</name><abbreviation>#{abbreviation}</abbreviation>" \
                "</organization></contributor>"
    source = File.read(xml).sub('flavor="standoc"', %(flavor="#{declared}"))
      .sub("<language>", "#{publisher}<language>")
    Metanorma::Standoc::Document::Root.from_xml(source)
  end

  def render_taste_document(base, taste, abbreviation)
    allow(Metanorma::Core::Flavors).to receive(:table)
      .and_return(taste_registry(base, taste, abbreviation))
    Metanorma::Html::Generator.generate(taste_document(base, abbreviation))
  end

  [["swf", "SWF"]].each do |taste, abbreviation|
    it "prints kaleidl's numbers for a #{taste} document" do
      html = render_taste_document(:ribose, taste.to_sym, abbreviation)
      expect(html).to include("Table</span> 1</span>", "Figure</span> 1</span>")
      expect(html).not_to include("Table</span> 5</span>")
    end
  end

  it "keeps the base flavor's numbering for a taste that is not listed" do
    html = render_taste_document(:iso, :mbxif, "MBXIF")
    expect(html).to include("Table</span> 1</span>")
  end

  it "finds the generic profile in this gem" do
    path = "../../../../lib/metanorma/generic/label_style.lml"
    expect(Metanorma::Html::LabelProfile.path_for("generic"))
      .to eq(File.expand_path(path, __dir__))
  end

  context "with a generic document" do
    def generic_document
      source = File.read(xml).sub('flavor="standoc"', 'flavor="generic"')
        .sub("</table>", "</table>#{requirement}")
      Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
        .flavor_class("generic").from_xml(source)
    end

    def requirement
      <<~XML
        <requirement id="req" autonum="3">
          <fmt-name><span class="fmt-caption-label">
            <span class="fmt-element-name">Requirement</span> <semx
              element="autonum" source="req">3</semx>
          </span></fmt-name>
        </requirement>
      XML
    end
    let(:html) { Metanorma::Html::Generator.generate(generic_document) }

    it "numbers tables and figures from the generic profile" do
      expect(html).to include("Table</span> 1</span>", "Figure</span> 1</span>")
    end

    it "replaces the presentation numbers in captions and references" do
      expect(html).not_to match(%r{(Table|Figure)</span> [45]</span>})
    end

    it "keeps isodoc's number for a requirement the profile leaves out" do
      expect(html).to include("Requirement</span> 3")
    end

    context "when the requirement contains a table and a figure" do
      def presented_note(id)
        <<~XML
          <note id="#{id}" autonum="9">
            <fmt-name><span class="fmt-caption-label">NOTE <semx element="autonum" source="#{id}">9</semx></span></fmt-name>
            <p>#{id}</p>
          </note>
        XML
      end

      def requirement
        <<~XML
          <requirement id="req">
            <description>
              <note anchor="first"/><table><note anchor="tn"/></table>
              <figure><note anchor="fn"/></figure><note anchor="last"/>
            </description>
            <fmt-provision><div type="requirement-description"><semx element="description">
              #{presented_note('first')}
              <table><tbody><tr><td>Cell</td></tr></tbody>#{presented_note('tn')}</table>
              <figure><pre>Sketch</pre>#{presented_note('fn')}</figure>
              #{presented_note('last')}
            </semx></div></fmt-provision>
          </requirement>
        XML
      end

      it "prints each note once in the provision's sequence" do
        labels = Nokogiri::HTML(html).css(".note-label").map(&:text)
        expect(labels).to eq(["NOTE 1", "NOTE 2", "NOTE 3", "NOTE 4"])
      end
    end
  end

  context "with notes and examples directly in generic annexes" do
    def annex_blocks(prefix)
      %w[example note].map do |type|
        id = "#{prefix}-#{type}"
        <<~XML
          <#{type} id="#{id}" autonum="99">
            <fmt-name><span class="fmt-caption-label">#{type.upcase} <semx element="autonum" source="#{id}">99</semx></span></fmt-name>
            <p>Text</p>
          </#{type}>
        XML
      end.join
    end

    def annex_document
      source = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="generic">
          <bibdata type="standard"><title>Annexes</title><language>en</language></bibdata>
          <sections/>
          <annex id="a" autonum="A"><title>First</title>
            #{annex_blocks('first')}#{annex_blocks('second')}
            <clause id="sub"><title>Sub</title>#{annex_blocks('inside')}</clause>
          </annex>
          <annex id="b" autonum="B"><title>Second</title>#{annex_blocks('next')}</annex>
        </metanorma>
      XML
      Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
        .flavor_class("generic").from_xml(source)
    end

    %w[note example].each do |type|
      it "restarts the #{type} sequence in each annex and annex clause" do
        ids = %W[first-#{type} second-#{type} inside-#{type} next-#{type}]
        expect(generic_numbers(annex_document, ids).values).to eq(%w[1 2 1 1])
      end
    end

    it "replaces stale note and example numbers before the first clause" do
      html = Nokogiri::HTML(Metanorma::Html::Generator.generate(annex_document))
      labels = html.css("#a .example-label, #a .note-label").map(&:text)
      expect(labels).to eq(["EXAMPLE 1", "NOTE 1", "EXAMPLE 2", "NOTE 2",
                            "EXAMPLE 1", "NOTE 1"])
    end
  end

  # In an annex isodoc points both caption markers at the subfigure.
  # Use stale numbers for both segments so preserving either cannot pass.
  context "with a generic annex subfigure" do
    def figure_label(parent)
      <<~XML.delete("\n")
        <span class="fmt-element-name">Figure</span> <semx element="autonum" source="ann">A</semx>
        <span class="fmt-autonum-delim">.</span><semx element="autonum" source="#{parent}">4</semx>
        <span class="fmt-autonum-delim">-</span><semx element="autonum" source="second">7</semx>
      XML
    end

    def annex_source
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="generic">
          <bibdata type="standard"><title>Pictures</title><language>en</language></bibdata>
          <sections><clause id="scope"><title>Scope</title>
            <p id="see">See <xref target="second"><semx element="xref" source="x">
              <fmt-xref target="second">#{figure_label('parent')}</fmt-xref>
            </semx></xref>.</p>
          </clause></sections>
          <annex id="ann" autonum="A"><title>Pictures</title>
            <figure id="parent" autonum="4">
              <figure id="first"/>
              <figure id="second" autonum="7">
                <name id="name">Detail</name>
                <fmt-name><span class="fmt-caption-label">#{figure_label('second')}</span><span class="fmt-caption-delim"> — </span><semx element="name" source="name">Detail</semx></fmt-name>
                <fmt-xref-label>#{figure_label('parent')}</fmt-xref-label>
              </figure>
            </figure>
          </annex>
        </metanorma>
      XML
    end

    let(:html) do
      root = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
        .flavor_class("generic").from_xml(annex_source)
      Nokogiri::HTML(Metanorma::Html::Generator.generate(root))
    end

    it "numbers the caption, list and reference alike", :aggregate_failures do
      label = "Figure A.1-2"
      expect(html.at_css("#second figcaption .caption-label").text).to eq(label)
      expect(html.at_css('.toc-link[href="#second"]').text).to start_with(label)
      expect(html.at_css('a.xref[href="#second"]').text).to eq(label)
    end
  end

  # The csa taste's own profile letters subfigures, which isodoc does not.
  context "with a CSA document declaring generic" do
    let(:renderer) { Metanorma::Html::StandardRenderer.new }

    before do
      allow(Metanorma::Core::Flavors).to receive(:table)
        .and_return(taste_registry(:generic, :csa, "CSA"))
    end

    it "resolves the CSA numbering policy" do
      renderer.generate_body(taste_document("generic", "CSA"))
      expect(renderer.send(:numbering_flavor).to_s).to eq("csa")
    end

    it "leaves profile numbering off" do
      renderer.generate_body(taste_document("generic", "CSA"))
      expect(renderer.numbering).to be_nil
    end

    it "keeps isodoc's numbers for a CSA document" do
      html = renderer.generate_body(taste_document("generic", "CSA"))
      expect(html).to include("Table</span> 5</span>", "Figure</span> 4</span>")
    end
  end

  %w[iec itu un cc ribose cie jcgm bipm iho ietf ieee].each do |flavor|
    it "prints kaleidl's numbers for #{flavor}" do
      expect(Metanorma::Html::LabelProfile.kaleidl?(flavor)).to be(true)
    end
  end

  # isodoc's IEC, CIE and JCGM cross-references build on ISO's.
  it "leaves units notes unnumbered for the ISO-based flavors" do
    %w[iec cie jcgm].each do |flavor|
      expect(Metanorma::Html::LabelProfile.units_notes?(flavor)).to be(false)
    end
  end

  it "takes no figure number for CIE source code" do
    expect(Metanorma::Html::LabelProfile.sourcecode_figures?("cie")).to be(false)
  end

  %w[iso jcgm].each do |declared|
    it "resolves jcgm for a JCGM document declaring #{declared}" do
      allow(Metanorma::Core::Flavors).to receive(:table)
        .and_return(taste_registry(:iso, :jcgm, "JCGM"))
      renderer = Metanorma::Html::StandardRenderer.new
      renderer.generate_body(taste_document(declared, "JCGM"))
      expect(renderer.send(:numbering_flavor).to_s).to eq("jcgm")
    end
  end

  it "resolves cie for a document declaring cie" do
    registry = Metanorma::Core::FlavorRegistry.new.register(
      Metanorma::Core::Flavor.new(name: :cie,
                                  model_root: "Metanorma::Standoc::Document::Root"),
    )
    allow(Metanorma::Core::Flavors).to receive(:table).and_return(registry)
    renderer = Metanorma::Html::StandardRenderer.new
    renderer.generate_body(taste_document("cie", "CIE"),
                           theme: Metanorma::Html::Theme.load("iso"))
    expect(renderer.send(:numbering_flavor).to_s).to eq("cie")
  end
end
