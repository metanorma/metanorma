# frozen_string_literal: true

require "spec_helper"

# The text of a non-mixed model whose content maps to an attribute
# (<xref rid="x">clause 2</xref>) renders whatever the parser recorded in
# element_order: the ordered walk's text entries on some lanes, the mapped
# attribute itself on the others.
RSpec.describe Metanorma::Document::Sts::HtmlRenderer do
  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :html_content_text_spec,
      reader_class: Metanorma::Iso::Document::Root,
    )
  end
  let(:sts_xml) do
    <<~XML
      <standard dtd-version="1.2">
        <front>
          <std-meta>
            <title-wrap><main>Content text</main></title-wrap>
            <std-ident><originator>ISO</originator></std-ident>
          </std-meta>
        </front>
        <body>
          <sec id="sec_1">
            <title>Scope</title>
            <p id="p_1">This standard defines <xref ref-type="sec" rid="sec_2">clause 2</xref>, and <xref ref-type="sec" rid="sec_3">clause 3<sup>a</sup></xref>.</p>
          </sec>
          <sec id="sec_2"><title>Terms</title></sec>
          <sec id="sec_3"><title>Symbols</title></sec>
        </body>
      </standard>
    XML
  end
  let(:html) { described_class.render(sts_xml, profile: profile.name) }

  before { Metanorma::Document::Sts::Profiles.register(profile) }
  after { Metanorma::Document::Sts::Profiles.delete(profile.name) }

  it "renders a cross-reference's own text" do
    expect(html).to include('<a href="#sec_2">clause 2</a>')
    expect(html).not_to include("[sec_2]")
  end

  it "renders the text ahead of the reference's child element" do
    expect(html).to match(%r{<a href="#sec_3">clause 3.{0,40}a})
  end
end
