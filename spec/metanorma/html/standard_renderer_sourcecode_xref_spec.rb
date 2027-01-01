# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Html::StandardRenderer do
  context "with embedded sourcecode cross-references" do
    let(:resolver) do
      Metanorma::Document::SiteModel::ContentLinkResolver.new(
        { "fig_State" => "/graphics.html#fig_State" },
      )
    end
    let(:renderer) do
      described_class.new.tap do |instance|
        instance.link_resolver = resolver
      end
    end

    def body(xml)
      Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock
        .from_xml("<sourcecode><body>#{xml}</body></sourcecode>").body
    end

    it "routes an embedded xref through the link resolver" do
      html = renderer.render_code_body_html(
        body(%(<fmt-xref target="fig_State">Figure 14</fmt-xref>)),
      )

      expect(html).to include('href="/graphics.html#fig_State"')
    end

    it "keeps the local fragment when no target is resolved" do
      html = renderer.render_code_body_html(
        body(%(<fmt-xref target="fig_Missing">Figure 14</fmt-xref>)),
      )

      expect(html).to include('href="#fig_Missing"')
    end

    context "when a reference sits beside its rendered copy" do
      let(:listing) do
        body(<<~XML.strip)
          name : <xref target="t1" id="x1">wibble</xref><semx element="xref" source="x1"><fmt-xref target="t1">wibble</fmt-xref></semx>; <span class="k">kind : <eref bibitemid="b1" citeas="Missing:b1" id="x2">wobble<localityStack><locality type="anchor"><referenceFrom>wobble_Missing_b1</referenceFrom></locality></localityStack></eref><semx element="eref" source="x2"><fmt-xref target="t2">wobble</fmt-xref></semx></span>;
        XML
      end

      it "renders the rendered copy only" do
        expect(renderer.render_code_body_html(listing)).to eq(
          'name : <a class="xref" href="#t1">wibble</a>; ' \
          'kind : <a class="xref" href="#t2">wobble</a>;',
        )
      end

      it "reads each reference once in the plain listing text" do
        expect(listing.decoded_content).to eq("name : wibble; kind : wobble;")
      end
    end

    it "keeps a reference whose rendered copy is empty" do
      listing = body(
        '<xref target="t1" id="x1">wibble</xref>' \
        '<semx element="xref" source="x1"/>',
      )

      expect(listing.decoded_content).to eq("wibble")
    end

    it "keeps a footnote that a rendered element points to" do
      listing = body(
        'a<fn id="f1" reference="1"><p>Zed.</p></fn>' \
        '<semx element="fn" source="f1">1</semx>',
      )

      expect(listing.decoded_content).to include("Zed.")
    end
  end
end
