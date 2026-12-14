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
  end

  context "with a flavor that falls back to isodoc's numbers" do
    subject(:html) { Metanorma::Html::Generator.generate(document) }

    it "prints isodoc's numbers" do
      expect(Metanorma::Html::LabelProfile.kaleidl?("standoc")).to be(false)
      expect(html).to include("Table</span> 5</span>")
      expect(html).to include("Figure</span> 4</span>")
    end
  end

  # isodoc's JIS figure numbers start at 2 when the document lists its
  # participants, so JIS prints kaleidl's.
  it "prints kaleidl's numbers for a JIS document" do
    html = Metanorma::Html::Generator.generate(parse("jis", xml))
    expect(html).to include("Figure</span> 1</span>")
    expect(html).not_to include("Figure</span> 4</span>")
  end

  # kaleidl numbers table notes, subfigures and figures in examples
  # unlike isodoc on the PDF Association samples, so that taste keeps
  # the numbers isodoc wrote.
  it "keeps isodoc's numbers for the PDF Association taste" do
    renderer = Metanorma::Html::Generator.renderer_for(document).new
    allow(renderer).to receive(:flavor_name).and_return("pdfa")

    html = renderer.generate_body(document)

    expect(renderer.numbering).to be_nil
    expect(html).to include("Table</span> 5</span>")
    expect(html).to include("Figure</span> 4</span>")
  end

  it "loads the flavor's own profile when the flavor prints kaleidl's numbers" do
    iso = parse("iso", File.join(fixtures, "iso/is/document-en.presentation.xml"))
    renderer = Metanorma::Html::Generator.renderer_for(iso).new
    renderer.generate_body(iso)
    expect(renderer.numbering).to be_a(Metanorma::Html::Labeller)
    expect(renderer.kaleidl_number("AnnexB")).to eq("B")
  end
end
