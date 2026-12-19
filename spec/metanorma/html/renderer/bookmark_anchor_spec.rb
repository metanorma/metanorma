# frozen_string_literal: true

require "moxml"
require "spec_helper"
require "metanorma/html/generator"

# Point anchors and hyperlinked listings: presentation XML moves the
# bookmark's id into @anchor (keeping @id only as the internal uuid),
# sections carry their own anchors inside their titles' semx slices,
# and sourcecode listings link their xrefs inline. Dropping any of
# these leaves every xref into the target dangling.
RSpec.describe "bookmark anchors and hyperlinked listings" do
  let(:renderer) { Metanorma::Html::BaseRenderer.new }

  it "renders a bookmark's anchor as its id" do
    model = Metanorma::Document::Components::IdElements::Bookmark.from_xml(
      '<bookmark id="_u1" anchor="widget_schema.widget"/>',
    )
    html = renderer.render_bookmark(model)
    expect(html).to include('id="widget_schema.widget"')
    expect(html).not_to include('id="_u1"')
  end

  it "falls back to the bookmark id when no anchor is present" do
    model = Metanorma::Document::Components::IdElements::Bookmark.from_xml(
      '<bookmark id="plain-id"/>',
    )
    expect(renderer.render_bookmark(model)).to include('id="plain-id"')
  end

  it "falls back to a bookmark's original-id when id is absent" do
    model = Metanorma::Document::Components::IdElements::Bookmark.from_xml(
      '<bookmark original-id="original-id"/>',
    )
    expect(renderer.render_bookmark(model)).to include('id="original-id"')
  end

  it "renders the target anchors of a footnote container's bodies" do
    model = Metanorma::Document::Components::Inline::FmtFootnoteContainerElement
      .from_xml(<<~XML)
        <fmt-footnote-container>
          <fmt-fn-body id="_fn" target="f1" reference="1">
            <semx element="fn" source="f1"><p id="p2">Body<bookmark id="_bm1"/> end.</p></semx>
          </fmt-fn-body>
        </fmt-footnote-container>
      XML
    expect(renderer.render(model)).to include('<a id="_bm1"></a>')
  end

  it "renders the anchors a section title carries" do
    model = Metanorma::StandardDocument::Sections::ClauseSection.from_xml(<<~XML)
      <clause id="widget_schema">
        <title>widget_schema <bookmark id="_b" anchor="widget_schema.widget"/></title>
        <p id="p1">Body</p>
      </clause>
    XML
    html = Metanorma::Html::Renderers::SectionRenderer.new(renderer)
      .render_section_title(model, 1)
    aggregate_failures do
      expect(html).to include('id="widget_schema.widget"')
      expect(html).to include("widget_schema")
    end
  end

  it "links the xrefs a sourcecode listing carries" do
    model = Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock
      .from_xml(<<~XML)
                <sourcecode id="s1" lang="express"><body>ENTITY widget;
        (* -> <semx element="xref" source="_x"><fmt-xref target="widget_schema.widget">widget</fmt-xref></semx>);</body></sourcecode>
      XML
    html = renderer.render(model)
    page = Moxml.new.parse_html("<body>#{html}</body>")
    link = page.root.xpath("//a").find { |a| a["class"] == "xref" }
    code = page.root.xpath("//code").first
    aggregate_failures do
      expect(link["href"]).to eq("#widget_schema.widget")
      expect(link.text).to eq("widget")
      expect(code.text).to include("ENTITY widget;")
    end
  end

  it "keeps a plain listing's text escaped as before" do
    model = Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock
      .from_xml(<<~XML)
        <sourcecode id="s2" lang="express"><body>a &lt; b</body></sourcecode>
      XML
    html = renderer.render(model)
    code = Moxml.new.parse_html("<body>#{html}</body>").root
      .xpath("//code").first
    aggregate_failures do
      expect(code.text).to eq("a < b")
      expect(html).not_to include("<semx")
    end
  end
end
