# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

RSpec.describe Metanorma::Html::StandardRenderer do
  let(:xml_path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:xml) { File.read(xml_path) }
  let(:doc) { Metanorma::Iso::Document::Root.from_xml(xml) }
  let(:html) { Metanorma::Html::Generator.generate(doc) }
  let(:page) { Nokogiri::HTML(html) }

  describe "#render_section" do
    context "with explicitly untitled clauses" do
      let(:renderer) { described_class.new }
      let(:untitled_clauses) do
        titled_child = <<~XML
          <clause id="titled-child" untitled="false">
            <title>Titled child</title><fmt-title>2.1.1.1.1.1. Titled child</fmt-title>
            <p>Titled child body.</p>
          </clause>
        XML
        5.downto(1).reduce(titled_child) do |child, depth|
          number = "2#{'.1' * (depth - 1)}"
          <<~XML
            <clause id="untitled-#{depth}" untitled="true">
              <fmt-title>#{number}.</fmt-title>
              <p>Untitled body #{depth}.</p>
              #{child}
            </clause>
          XML
        end
      end
      let(:xml) do
        <<~XML
          <clause id="parent">
            <title>Titled parent</title><fmt-title>1. Titled parent</fmt-title>
            <p>Parent body.</p>
            #{untitled_clauses}
          </clause>
        XML
      end
      let(:doc) do
        Metanorma::Standoc::Document::Sections::ClauseSection.from_xml(xml)
      end
      let(:html) { renderer.render(doc, level: 1) }
      let(:page) { Nokogiri::HTML.fragment(html) }

      it "excludes five nested untitled levels while preserving titled entries" do
        expect(page.at_css("#titled-child").text).to include("Titled child body.")
        toc = Nokogiri::HTML.fragment(renderer.build_toc_html(renderer.toc_entries))
        expect(toc.css("a").map { |link| link["href"] })
          .to eq(%w[#parent #titled-child])
        expect(renderer.toc_entries.map { |entry| entry[:text] })
          .to eq(["1. Titled parent", "2.1.1.1.1.1. Titled child"])
      end

      it "renders the numbers and content at every untitled level" do
        (1..5).each do |depth|
          section = page.at_css("#untitled-#{depth}")
          number = "2#{'.1' * (depth - 1)}"
          expect(section.at_css("h#{depth + 1}").text).to eq("#{number}.")
          expect(section.at_css("p").text).to eq("Untitled body #{depth}.")
        end
      end
    end

    context "with a title-less inline clause" do
      let(:renderer) { described_class.new }
      let(:xml) do
        <<~XML
          <clause id="untitled" inline-header="true">
            <fmt-title><span class="fmt-caption-label">3.1.</span></fmt-title>
            <p id="body">Clause body.</p>
            <clause id="child">
              <title>Child title</title>
              <fmt-title>3.1.1. Child title</fmt-title>
              <p>Child body.</p>
            </clause>
          </clause>
        XML
      end
      let(:doc) do
        Metanorma::Standoc::Document::Sections::ClauseSection.from_xml(xml)
      end
      let(:html) { renderer.render(doc, level: 2) }
      let(:page) { Nokogiri::HTML.fragment(html) }

      it "renders only the number inline immediately before the body" do
        section = page.at_css("#untitled")
        expect(section.xpath("./h1|./h2|./h3|./h4|./h5|./h6")).to be_empty
        label = section.at_css("span.inline-header")
        expect(label.at_css("b").text).to eq("3.1.")
        expect(label.next_element["id"]).to eq("body")
        expect(page.at_css("#body").text).to eq("Clause body.")
      end

      it "omits the clause from the TOC and retains its titled descendant" do
        expect(page.at_css("#child h3").text).to eq("3.1.1. Child title")
        toc = Nokogiri::HTML.fragment(renderer.build_toc_html(renderer.toc_entries))
        expect(toc.css("a").map { |link| link["href"] }).to eq(["#child"])
      end

      it "keeps headings and TOC entries for clauses with semantic titles" do
        doc.title = doc.clause.first.title
        expect(page.at_css("#untitled > h2").text).to eq("3.1.")
        expect(renderer.toc_entries.map { |entry| entry[:id] })
          .to eq(%w[untitled child])
      end

      it "preserves an explicit non-inline heading" do
        doc.inline_header = false
        expect(page.at_css("#untitled > h2").text).to eq("3.1.")
        expect(renderer.toc_entries.map { |entry| entry[:id] })
          .to eq(%w[untitled child])
      end

      it "retains titled descendants when inline-header is absent" do
        doc.inline_header = nil
        expect(page.at_css("#untitled > h2")).to be_nil
        expect(page.at_css("#child h3").text).to eq("3.1.1. Child title")
        expect(renderer.toc_entries.map { |entry| entry[:id] }).to eq(["child"])
      end

      it "keeps formatted title text as a heading when inline-header is absent" do
        doc.inline_header = nil
        doc.fmt_title = doc.fmt_title.class.from_xml(<<~XML)
          <fmt-title><span class="fmt-caption-label">3.1.</span> Heading</fmt-title>
        XML
        expect(page.at_css("#untitled > h2").text).to eq("3.1. Heading")
        expect(renderer.toc_entries.map { |entry| entry[:id] })
          .to eq(%w[untitled child])
      end
    end

    it "renders clause sections with nested headings" do
      headings = page.css("main div[id] h2, main div[id] h3")
      expect(headings.length).to be > 0
    end

    it "renders terms sections with TermNum headings" do
      expect(page.at_css(".TermNum")).not_to be_nil
    end

    it "renders foreword with foreword-title class" do
      expect(page.at_css(".foreword-title")).not_to be_nil
    end

    it "does not emit raw XML class names in sections" do
      xml_classes = %w[ForewordTitle IntroTitle Section3 Annex]
      all_classes = page.css("[class]").flat_map do |el|
        el["class"].split(/\s+/)
      end.uniq
      expect(all_classes & xml_classes).to be_empty
    end

    it "renders all main sections inside main element" do
      main = page.at_css("main")
      expect(main).not_to be_nil
      expect(main.inner_html.length).to be > 100
    end
  end
end
