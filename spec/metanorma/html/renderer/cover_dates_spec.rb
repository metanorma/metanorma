# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# cover_dates_html returns its own coverpage-dates wrapper; the cover
# template must insert it bare (as it does tc_html and stage_html)
# rather than wrapping the block a second time.
RSpec.describe "cover dates markup" do
  let(:document) do
    Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata>
          <title language="en">Title</title>
          <docidentifier>TEST 1</docidentifier>
          <date type="published"><on>2026</on></date>
        </bibdata>
        <sections><clause id="c"><title>Main</title><p>Content</p></clause></sections>
      </metanorma>
    XML
  end

  it "wraps the dates block once, not twice" do
    html = Metanorma::Html::StandardRenderer.new.generate_full_document(document)

    aggregate_failures do
      expect(html).to include(%(<div class="coverpage-dates">))
      expect(html).not_to include(
        %(<div class="coverpage-dates"><div class="coverpage-dates">),
      )
    end
  end
end
