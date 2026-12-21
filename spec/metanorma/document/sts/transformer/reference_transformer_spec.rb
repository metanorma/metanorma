# frozen_string_literal: true

require "spec_helper"
begin
  require "metanorma/iso/sts/validator"
rescue LoadError
  nil
end

# A references section's own normative flag decides what it is; without the
# flag the heuristic stays. A back-matter bibliography that carries
# paragraphs is still a bibliography, and keeps them (#251).
RSpec.describe Metanorma::Document::Sts::Transformer::ReferenceTransformer do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :bibliography_flag_spec,
      reader_class: Metanorma::Iso::Document::Root,
    )
  end

  def document(normative_refs, bibliography, text: "Text.")
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
          <title language="en" type="main">References</title>
          <language>en</language>
        </bibdata>
        <sections>
          <clause id="scope" displayorder="1"><title>Scope</title><p>#{text}</p></clause>
          #{normative_refs}
        </sections>
        <bibliography>#{bibliography}</bibliography>
      </metanorma>
    XML
  end

  before { Metanorma::Document::Sts::Profiles.register(profile) }
  after { Metanorma::Document::Sts::Profiles.delete(profile.name) }

  describe "a bibliography that carries paragraphs" do
    let(:bibliography) do
      <<~XML
        <references id="bibl" normative="false">
          <title>Bibliography</title>
          <p id="p1">Change history: Amendment 1:2008.</p>
          <bibitem id="ref1"><docidentifier>ISO 1</docidentifier><formattedref>First</formattedref></bibitem>
        </references>
      XML
    end
    let(:sts) do
      Metanorma::Document::Sts.convert(document("", bibliography),
                                       profile: profile.name)
    end

    it "stays a ref-list, not normative references" do
      expect(sts).to match(%r{<ref-list[^>]*content-type="bibl">})
      expect(sts).not_to include('sec-type="norm-refs"')
    end

    # The <p> precedes the entries in the ref-list content model; where it
    # serializes depends on the sts gem's mapping (sts-ruby#78).
    it "keeps its paragraphs and numbers its entries" do
      list = sts[/<ref-list[^>]*content-type="bibl".*?<\/ref-list>/m]
      expect(list).to include("<title>Bibliography</title>",
                              "<p id=\"p1\">Change history: Amendment 1:2008.</p>",
                              "<ref id=\"ref1\">", "<label>[1]</label>")
    end
  end

  describe "normative references" do
    let(:normative_refs) do
      <<~XML
        <references id="norm" normative="true" displayorder="2">
          <title>Normative references</title>
          <p id="p0">The following documents are referred to.</p>
          <bibitem id="std1"><docidentifier>ISO 2</docidentifier><formattedref>Second</formattedref></bibitem>
        </references>
      XML
    end
    let(:sts) do
      Metanorma::Document::Sts.convert(document(normative_refs, ""),
                                       profile: profile.name)
    end

    it "stay a normative references sec without entry numbering" do
      expect(sts).to match(%r{<sec[^>]*sec-type="norm-refs"})
      expect(sts).to match(%r{<ref-list[^>]*content-type="norm-refs">})
      expect(sts).not_to match(%r{<ref id="std1">\s*<label>})
    end
  end

  describe "a normative citation" do
    let(:reference_identifier) { "ISO 16634:—" }
    let(:urn_identifier) { "" }
    let(:normative_refs) do
      <<~XML
        <references id="norm" normative="true" displayorder="2">
          <title>Normative references</title>
          <bibitem id="ISO16634">
            <docidentifier>#{reference_identifier}</docidentifier>
            #{urn_identifier}
            <formattedref>Determination of the total nitrogen content</formattedref>
            <note type="Unpublished-Status"><p>Under preparation.</p></note>
          </bibitem>
        </references>
      XML
    end
    let(:designation) { reference_identifier }
    let(:sts) do
      Metanorma::Document::Sts.convert(
        document(normative_refs, "", text: "See #{citation}."),
        profile: profile.name,
      )
    end
    let(:xml) { Nokogiri::XML(sts) }

    def citation
      <<~XML.strip
        <eref bibitemid="ISO16634" id="cite"/><semx element="eref" source="cite"><fmt-xref target="ISO16634">#{designation}</fmt-xref></semx>
      XML
    end

    it "emits an undated inline standard without a std-id or bibr xref" do
      std = xml.at_xpath("//body/sec/p/std")
      expect(std).not_to be_nil
      expect(std["type"]).to eq("undated")
      expect(std.at_xpath("std-ref").text).to eq("ISO 16634:—")
      expect(xml.xpath("//std/std-id")).to be_empty
      expect(xml.xpath("//xref[@ref-type='bibr'][@rid='ISO16634']")).to be_empty
    end

    it "does not raise the bibliography cross-reference finding" do
      report = Metanorma::Iso::Sts::Validator.new.validate(sts)
      expect(report.errors.map(&:rule_id)).not_to include("iso-gdg-10.1.6-1")
    end

    context "with a citation locality" do
      let(:designation) { "ISO 16634:—, Clause 9" }

      it "keeps the locality after the inline standard" do
        paragraph = xml.at_xpath("//body/sec/p[std]")
        expect(paragraph).not_to be_nil
        expect(paragraph.at_xpath("std/std-ref").text).to eq("ISO 16634:—")
        expect(paragraph.at_xpath("std").next_sibling.text).to eq(", Clause 9.")
        expect(paragraph.text).to eq("See ISO 16634:—, Clause 9.")
      end
    end

    { "empty" => "", "whitespace-only" => "  " }.each do |kind, identifier|
      context "when the document identifier is #{kind}" do
        let(:reference_identifier) { identifier }
        let(:designation) { "Some text" }

        it "preserves the visible citation in a bibliography cross-reference" do
          paragraph = xml.at_xpath("//body/sec[@id='scope']/p")
          expect(paragraph.xpath("std")).to be_empty
          xref = paragraph.at_xpath("xref[@ref-type='bibr'][@rid='ISO16634']")
          expect(xref&.text).to eq("Some text")
        end
      end
    end

    context "when the reference supplies a URN" do
      let(:reference_identifier) { "ISO 7301:2011" }
      let(:urn_identifier) do
        '<docidentifier type="URN">urn:iso:std:iso:7301:ed-3:en</docidentifier>'
      end

      it "keeps the dated identity and URN in the inline citation" do
        std = xml.at_xpath("//body/sec/p/std")
        expect(std["type"]).to eq("dated")
        expect(std.at_xpath("std-ref").text).to eq(reference_identifier)
        sid = std.at_xpath("std-id[@std-id-link-type='urn'][@std-id-type='dated']")
        expect(sid.text).to eq("urn:iso:std:iso:7301:ed-3:en")
      end
    end
  end
end
