# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Sts::Transformer::IdGenerator do
  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :id_generator_spec,
      reader_class: Metanorma::Iso::Document::Root,
    )
  end
  let(:input_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
          <title language="en" type="main">Ids</title>
          <language>en</language>
        </bibdata>
        <preface>
          <introduction id="_intro" obligation="informative"><title>Introduction</title>
            <p id="_p1">See <xref target="fig-1" id="_x1"></xref><semx element="xref" source="_x1"><fmt-xref target="fig-1">Figure 1</fmt-xref></semx>.</p>
            <figure id="fig-1" anchor="fig-1">
              <name>Framework</name>
              <image id="_img1" mimetype="image/png" filename="framework.png"/>
            </figure>
          </introduction>
        </preface>
        <sections>
          <clause id="_scope" obligation="normative"><title>Scope</title>
            <p id="_p2">Recorded per <xref target="tab-kept" id="_x3"></xref><semx element="xref" source="_x3"><fmt-xref target="tab-kept">Table 1</fmt-xref></semx>.</p>
            <table id="_t1" anchor="tab-kept"><name>Table 1 — Record</name>
              <tbody><tr><td>Value</td></tr></tbody>
            </table>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:source) do
    Metanorma::Document::Sts::Transformer::SourceDocument.parse(input_xml, profile: profile)
  end
  let(:generator) { described_class.new.pre_register(source) }

  describe "#figure_id" do
    let(:generator) { described_class.new }

    it "numbers figures fig_1, fig_2 in call order and is stable per figure" do
      fig_a = Object.new
      fig_b = Object.new
      expect(generator.figure_id(fig_a)).to eq("fig_1")
      expect(generator.figure_id(fig_b)).to eq("fig_2")
      expect(generator.figure_id(fig_a)).to eq("fig_1")
    end
  end

  describe "#pre_register" do
    it "walks the preface sections first, so the introduction figure is fig_1" do
      expect(generator.remap("fig-1")).to eq("fig_1")
    end

    it "maps an anchor to the id its element keeps" do
      expect(generator.remap("tab-kept")).to eq("_t1")
    end
  end

  describe "#resolvable?" do
    it "knows a renamed id, a kept source id and nothing else" do
      expect(generator.resolvable?("fig_1")).to be(true)
      expect(generator.resolvable?("_t1")).to be(true)
      expect(generator.resolvable?("_p1")).to be(true)
      expect(generator.resolvable?("nowhere")).to be(false)
    end
  end

  describe "walk resilience against mis-shaped collections" do
    let(:profile) do
      Metanorma::Document::Sts::Profile.new(
        name: :id_generator_spec,
        reader_class: Metanorma::Iso::Document::Root,
      )
    end

    let(:source) do
      Metanorma::Document::Sts::Transformer::SourceDocument
        .parse(input_xml, profile: profile)
    end

    it "skips raw Array entries in the section walk instead of raising" do
      section = source.sections.first
      source.sections << [section]

      expect { described_class.new.pre_register(source) }.not_to raise_error
      expect(generator.remap("fig-1")).to eq("fig_1")
    end

    it "skips raw Array term entries instead of raising" do
      terms_section = source.sections.find { |s| s.respond_to?(:term) && s.term }
      skip "fixture carries no terms section" unless terms_section

      terms_section.term << [terms_section.term.first]
      expect { described_class.new.pre_register(source) }.not_to raise_error
    end
  end
end
