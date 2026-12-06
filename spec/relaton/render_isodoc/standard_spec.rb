# frozen_string_literal: true

require_relative "../../spec_helper"
require "relaton/bib"

RSpec.describe "the IsoDoc citation style's resource forms" do
  def render(xml)
    Relaton::Render::Iso690::Renderer.render(
      Relaton::Bib::Item.from_xml(xml),
      style: Relaton::Render::IsoDoc::General::STYLE_PATH,
    )
  end

  # The biblio-tag ahead of the formattedref carries a standard's
  # designation; the composition never repeats it
  it "renders a standard through the report form, without its designation" do
    out = render(<<~XML)
      <bibitem type="standard">
        <title>Quality management systems - Requirements</title>
        <docidentifier type="ISO" primary="true">ISO 9001:2015</docidentifier>
        <date type="published"><on>2015</on></date>
      </bibitem>
    XML
    expect(out).to eq "<em>Quality management systems - Requirements</em>. 2015."
  end

  # The host's creator and the volume arrive with relaton's clause 8
  # rendering (relaton/relaton#662); the released engine a bundle may
  # still resolve gives the component part its earlier form
  def requires_clause_8_rendering
    unless defined?(::Relaton::Render::Iso690::Grammar)
      skip "needs relaton's clause 8 rendering of component parts"
    end
  end

  # 8.3: In:, the host's creator, the host title, then the volume and
  # the pages of the part
  it "renders a component part with its host, volume and pages" do
    requires_clause_8_rendering
    out = render(<<~XML)
      <bibitem type="inbook">
        <title>Type 2 Diabetes</title>
        <contributor><role type="author"/><person><name><surname>Juturu</surname><forename>Vijaya</forename></name></person></contributor>
        <relation type="includedIn">
          <bibitem>
            <title>Encyclopedia of Obesity</title>
            <contributor><role type="editor"/><person><name><surname>Keller</surname><forename>Kathleen</forename></name></person></contributor>
          </bibitem>
        </relation>
        <contributor><role type="publisher"/><organization><name>Sage Publications</name></organization></contributor>
        <date type="published"><on>2008</on></date>
        <extent><locality type="volume"><referenceFrom>2</referenceFrom></locality><locality type="page"><referenceFrom>158</referenceFrom><referenceTo>159</referenceTo></locality></extent>
        <docidentifier type="ISBN">978-1412952385</docidentifier>
        <uri type="src">https://example.org/book</uri>
      </bibitem>
    XML
    expect(out).to eq "JUTURU, Vijaya. <em>Type 2 Diabetes</em>. " \
                      "In: KELLER, Kathleen (ed.). <em>Encyclopedia of Obesity</em>. " \
                      "Sage Publications, 2008. vol. 2, pp. 158–159. " \
                      "Available at: <link target=\"https://example.org/book\">https://example.org/book</link>."
  end

  # 8.4: the host serial with no In:, then the volume, issue and pages
  it "renders a serial part with its serial, volume, issue and pages" do
    requires_clause_8_rendering
    out = render(<<~XML)
      <bibitem type="article">
        <title>A part</title>
        <contributor><role type="author"/><person><name><surname>Doe</surname><forename>Jane</forename></name></person></contributor>
        <relation type="includedIn"><bibitem><title>Journal of Tests</title></bibitem></relation>
        <date type="published"><on>2020</on></date>
        <extent>
          <locality type="volume"><referenceFrom>12</referenceFrom></locality>
          <locality type="issue"><referenceFrom>3</referenceFrom></locality>
          <locality type="page"><referenceFrom>45</referenceFrom><referenceTo>52</referenceTo></locality>
        </extent>
      </bibitem>
    XML
    expect(out).to eq "DOE, Jane. <em>A part</em>. <em>Journal of Tests</em>. " \
                      "2020. vol. 12, no. 3, pp. 45–52."
  end

  # 8.11: a report's series follows its date
  it "cites a report's series after its date" do
    out = render(<<~XML)
      <bibitem type="techreport">
        <title>Income and poverty in the United States: 2017</title>
        <contributor><role type="author"/><organization><name>U.S. Census Bureau</name></organization></contributor>
        <series><title>Current Population Reports</title><number>P60-263</number></series>
        <date type="published"><on>2018</on></date>
      </bibitem>
    XML
    expect(out).to eq "U.S. CENSUS BUREAU. " \
                      "<em>Income and poverty in the United States: 2017</em>. " \
                      "2018. <em>Current Population Reports</em>, no. P60-263."
  end
end
