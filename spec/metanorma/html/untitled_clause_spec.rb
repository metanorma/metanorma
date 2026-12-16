# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

RSpec.describe Metanorma::Html::StandardRenderer do
  (1..5).each do |level|
    shared_examples "an untitled clause at level #{level}" do
      let(:number) { Array.new(level, "1").join(".") }
      let(:xml) do
        <<~XML
          <clause id="untitled" #{inline_header}>
            <fmt-title><span class="fmt-caption-label">#{number}.</span></fmt-title>
            <p id="body">Clause body.</p>
          </clause>
        XML
      end
      let(:clause) do
        Metanorma::Standoc::Document::Sections::ClauseSection.from_xml(xml)
      end
      let(:renderer) { described_class.new }
      let(:page) { Nokogiri::HTML.fragment(renderer.render(clause, level: level)) }

      it "keeps only the number inline before the first paragraph" do
        section = page.at_css("#untitled")
        expect(section.css("h1, h2, h3, h4, h5, h6")).to be_empty
        label = section.at_css("span.inline-header.zzMoveToFollowing")
        expect(label.text).to eq("#{number}.")
        expect(label.at_css("b").text).to eq("#{number}.")
        expect(label.next_element["id"]).to eq("body")
        expect(section.element_children.map(&:text))
          .to eq(["#{number}.", "Clause body."])
      end

      it "omits the clause from both the TOC registry and rendered TOC" do
        expect(page.at_css("#untitled")).not_to be_nil
        expect(renderer.toc_entries).to be_empty
        toc = Nokogiri::HTML.fragment(renderer.build_toc_html(renderer.toc_entries))
        expect(toc.css('a[href="#untitled"]')).to be_empty
      end
    end

    context "with inline-header at level #{level}" do
      let(:inline_header) { 'inline-header="true"' }

      it_behaves_like "an untitled clause at level #{level}"
    end

    context "without inline-header at level #{level}" do
      let(:inline_header) { "" }

      it_behaves_like "an untitled clause at level #{level}"
    end
  end
end
