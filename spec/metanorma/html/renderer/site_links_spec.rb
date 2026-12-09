# frozen_string_literal: true

require "spec_helper"

# Both places that write same-page links (fmt-xref and xref) take their URL
# from the site's link resolver when one is set, and stay "#id" without it.
RSpec.describe "same-page links in a multi-page site" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }
  let(:inline) { Metanorma::Document::Components::Inline }
  let(:fmt_xref) { inline::FmtXrefElement.from_xml('<fmt-xref target="t1">Clause 1</fmt-xref>') }
  let(:xref) { inline::XrefElement.from_xml('<xref target="t1">Clause 1</xref>') }
  let(:resolver) do
    Class.new do
      def href_for(target) = target == "t1" ? "../a/clauses/1.html#t1" : nil
    end.new
  end

  def html(element) = renderer.render_inline_element(element)

  it "keeps #id when no site is being built" do
    expect(html(fmt_xref)).to include('href="#t1"')
    expect(html(xref)).to include('href="#t1"')
  end

  it "uses the resolver's page URL" do
    renderer.link_resolver = resolver
    expect(html(fmt_xref)).to include('href="../a/clauses/1.html#t1"')
    expect(html(xref)).to include('href="../a/clauses/1.html#t1"')
  end

  it "writes the text without a link when the target is missing" do
    renderer.link_resolver = resolver
    [inline::FmtXrefElement.from_xml('<fmt-xref target="gone">Clause 9</fmt-xref>'),
     inline::XrefElement.from_xml('<xref target="gone">Clause 9</xref>')].each do |el|
      out = html(el)
      expect(out).to include("Clause 9")
      expect(out).not_to include("<a ")
    end
  end

  it "escapes a resolved URL once" do
    renderer.link_resolver = Class.new do
      def href_for(_target) = "p.html?a=1&b=2\"x"
    end.new
    [fmt_xref, xref].each do |el|
      expect(html(el)).to include('href="p.html?a=1&amp;b=2&quot;x"')
    end
  end

  it "keeps the id of an xref whose target is missing, without a link" do
    renderer.link_resolver = resolver
    el = inline::XrefElement.from_xml('<xref id="backlink" target="gone">Clause 9</xref>')
    out = html(el)
    expect(out).to include('id="backlink"')
    expect(out).to include("Clause 9")
    expect(out).not_to include("<a ")
    expect(html(inline::XrefElement.from_xml('<xref target="gone">Clause 9</xref>'))).not_to include("<span")
  end

  it "checks the target of an eref and an fmt-eref with the resolver, and still writes only text" do
    cited = []
    renderer.link_resolver = Class.new do
      define_method(:cite) { |target| cited << target }
    end.new
    out = [inline::ErefElement.from_xml('<eref bibitemid="work-a">A work</eref>'),
           inline::FmtErefElement.from_xml('<fmt-eref bibitemid="work-b">B work</fmt-eref>')]
      .map { |el| html(el) }
    expect(cited).to eq(%w[work-a work-b])
    expect(out).to eq(["A work", "B work"])
  end
end
