# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/standard_renderer"

# The renderer's section-title logic splits a formatted title into its
# caption labels and the text outside them: a clause whose title is only
# its number (presentation XML may omit inline-header) renders as an
# inline header, not a heading.
RSpec.describe Metanorma::Html::StandardRenderer do
  let(:renderer) { described_class.new }

  def clause(xml)
    Metanorma::Standoc::Document::Sections::ClauseSection.from_xml(xml)
  end

  let(:number_only) do
    clause('<clause id="c1"><fmt-title><span class="fmt-caption-label">' \
           '<semx element="autonum">1</semx></span></fmt-title></clause>')
  end

  let(:titled) do
    clause('<clause id="c2"><fmt-title><span class="fmt-caption-label">' \
           '<semx element="autonum">2</semx></span><tab/>' \
           "<span>Scope</span></fmt-title></clause>")
  end

  describe "#caption_label_split" do
    it "splits a number-only title into its label and empty text" do
      expect(renderer.caption_label_split(number_only.fmt_title)).to eq([1, ""])
    end

    it "keeps the text outside the caption label" do
      expect(renderer.caption_label_split(titled.fmt_title)).to eq([1, "Scope"])
    end
  end

  describe "#untitled_inline_section?" do
    it "treats a number-only title as an inline header" do
      expect(renderer.untitled_inline_section?(number_only,
                                               number_only.fmt_title)).to be true
    end

    it "treats a clause with a title as a heading" do
      expect(renderer.untitled_inline_section?(titled,
                                               titled.fmt_title)).to be false
    end
  end
end
