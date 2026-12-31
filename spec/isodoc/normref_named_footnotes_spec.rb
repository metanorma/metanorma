require "spec_helper"

RSpec.describe "Named footnotes on normative reference entries" do
  it "reuses one footnote body and number for repeated named references" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[PLRM3,Adobe PostScript Language Third Edition]]], Adobe footnote:norm_refs_2[Note A.]
      * [[[adobe_glyphs,Adobe Glyph List for New Fonts]]], Adobe footnote:norm_refs_2[]
      * [[[adobe_sig,Adobe PDF Signature]]], Adobe footnote:norm_refs_1[Note B.]
      * [[[adobe_tiff,Adobe TIFF]]], Adobe footnote:norm_refs_1[]
    INPUT
    semantic = Asciidoctor.convert(input, *OPTIONS)
    pres = moxml_tree(
      Metanorma::Presentation::XMLConvert.new({}).convert("test", semantic, true),
    )
    refs = pres.xpath("//*[local-name()='bibitem']")
    fns = refs.map { |b| b.at(".//*[local-name()='fn']") }

    expect(fns.map { |f| f["reference"] }).to eq %w[1 1 2 2]
    expect(fns[0]["target"]).to eq fns[1]["target"]
    expect(fns[2]["target"]).to eq fns[3]["target"]
    expect(fns[0]["target"]).not_to eq fns[2]["target"]

    bodies = pres.xpath("//*[local-name()='fmt-fn-body']")
    expect(bodies.size).to eq 2
    expect(bodies.map { |b| b.text[/Note [AB]/] }).to eq ["Note A", "Note B"]
  end
end
