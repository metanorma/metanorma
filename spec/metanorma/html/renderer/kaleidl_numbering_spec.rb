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

  def taste_document(declared, abbreviation, extra = "")
    publisher = '<contributor><role type="author"/><organization>' \
                "<name>X</name><abbreviation>#{abbreviation}</abbreviation>" \
                "</organization></contributor>"
    source = File.read(xml).sub('flavor="standoc"', %(flavor="#{declared}"))
      .sub("<language>", "#{publisher}<language>")
      .sub('<p id="p1">', "#{extra}<p id=\"p1\">")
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
    html = render_taste_document(:iso, :iala, "IALA")
    expect(html).to include("Table</span> 1</span>")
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

  # wmo rides iho, which prints kaleidl's numbers too: without its own
  # entry a WMO document takes the IHO profile. Subfigures are what the
  # wmo profile in metanorma-taste 1.1.50 numbers differently from isodoc.
  it "numbers a WMO document from the wmo taste's profile" do
    allow(Metanorma::Core::Flavors).to receive(:table)
      .and_return(taste_registry(:iho, :wmo, "WMO"))
    figures = '<figure id="f1"><figure id="s1"/><figure id="s2"/></figure>'
    renderer = Metanorma::Html::StandardRenderer.new
    renderer.generate_body(taste_document("iho", "WMO", figures))
    expect(renderer.send(:numbering_flavor).to_s).to eq("wmo")
    expect(renderer.numbering.label_for_id("s2").value).to eq("Figure 1-1-2")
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
