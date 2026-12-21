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
  end
end
