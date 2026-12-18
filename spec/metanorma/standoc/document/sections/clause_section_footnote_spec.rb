# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# Presentation footnote bodies live in a fmt-footnote-container; the
# section model must keep the container so the HTML engine can emit the
# bookmark anchors the xrefs target.
RSpec.describe Metanorma::Standoc::Document::Sections::ClauseSection do
  let(:section) do
    described_class.from_xml(<<~XML)
      <clause id="c1"><title>Clause</title>
      <p id="p1">Text<fn id="f1" reference="1" target="_fn"/></p>
      <fmt-footnote-container>
        <fmt-fn-body id="_fn" target="f1" reference="1">
          <semx element="fn" source="f1"><p id="p2">Body<bookmark id="_bm1"/> end.</p></semx>
        </fmt-fn-body>
      </fmt-footnote-container>
      </clause>
    XML
  end

  it "reads the footnote container" do
    expect(section.fmt_footnote_containers.size).to eq 1
    expect(section.fmt_footnote_containers.first.fmt_fn_body.size).to eq 1
  end

  it "keeps the footnote container among the blocks" do
    kinds = section.blocks.map { |b| b.class.name.split("::").last }

    expect(kinds).to eq %w[ParagraphBlock FmtFootnoteContainerElement]
  end
end
