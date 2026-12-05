# frozen_string_literal: true

require_relative "../../spec_helper"
require "relaton/bib"

RSpec.describe "the IsoDoc citation style's standard form" do
  # The biblio-tag ahead of the formattedref carries a standard's
  # designation; the composition never repeats it
  def standard
    Relaton::Bib::Item.from_xml(<<~XML)
      <bibitem type="standard">
        <title>Quality management systems - Requirements</title>
        <docidentifier type="ISO" primary="true">ISO 9001:2015</docidentifier>
        <date type="published"><on>2015</on></date>
      </bibitem>
    XML
  end

  it "renders a standard through the report form, without its designation" do
    out = Relaton::Render::Iso690::Renderer.render(
      standard, style: Relaton::Render::IsoDoc::General::STYLE_PATH
    )
    expect(out).to eq "<em>Quality management systems - Requirements</em>. 2015."
  end
end
