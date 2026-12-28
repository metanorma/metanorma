# frozen_string_literal: true

require "spec_helper"

# The consolidated gem's Standoc document model names its bibdata
# attributes the base-tree way (docidentifier, title). The forward
# SourceDocument reads the flavor roots' spelling (doc_identifier,
# titles, and a composed title model). These fixture models supply
# that reader surface so the forward engine can run without a flavor
# gem in the bundle.
module StsReverseRoundTripFixture
  PRESENTATION_XML = <<~XML
    <metanorma
      xmlns="https://www.metanorma.org/ns/standoc"
      type="presentation">
      <bibdata type="standard">
        <title language="en" type="main">Round Trip Sample</title>
        <docidentifier type="ISO">ISO 9:2024</docidentifier>
        <language>en</language>
        <date type="published">2024</date>
      </bibdata>
      <sections>
        <clause id="_scope" type="scope" displayorder="1">
          <title>Scope</title>
          <p id="_p1">Widgets, <xref target="_scope">Clause 1</xref>.</p>
        </clause>
        <clause id="_terms" type="terms" displayorder="2">
          <title>Terms and definitions</title>
          <p id="_p2">A <strong>term</strong> is defined here.</p>
        </clause>
      </sections>
    </metanorma>
  XML

  class Title < Lutaml::Model::Serializable
    attribute :type, :string
    attribute :language, :string
    attribute :content, :string, collection: true

    xml do
      element "title"
      mixed_content
      map_attribute "type", to: :type
      map_attribute "language", to: :language
      map_content to: :content
    end
  end

  class DocIdentifier < Lutaml::Model::Serializable
    attribute :type, :string
    attribute :value, :string

    xml do
      element "docidentifier"
      map_attribute "type", to: :type
      map_content to: :value
    end
  end

  class Language < Lutaml::Model::Serializable
    attribute :value, :string

    xml do
      element "language"
      map_content to: :value
    end
  end

  class BibData < Lutaml::Model::Serializable
    attribute :titles, Title, collection: true
    attribute :doc_identifier, DocIdentifier, collection: true
    attribute :language, Language, collection: true

    xml do
      element "bibdata"
      map_element "title", to: :titles
      map_element "docidentifier", to: :doc_identifier
      map_element "language", to: :language
    end
  end

  class Root < Lutaml::Model::Serializable
    attribute :bibdata, BibData
    attribute :preface, Metanorma::Standoc::Document::Sections::Preface
    attribute :sections, Metanorma::Standoc::Document::Sections::Sections
    attribute :annex, Metanorma::Standoc::Document::Sections::AnnexSection,
              collection: true
    attribute :bibliography,
              Metanorma::Standoc::Document::Sections::BibliographySection

    xml do
      element "metanorma"
      ordered
      namespace Metanorma::Standoc::Document::Namespace
      map_element "bibdata", to: :bibdata
      map_element "preface", to: :preface
      map_element "sections", to: :sections
      map_element "annex", to: :annex
      map_element "bibliography", to: :bibliography
    end
  end
end

# Memoizes the forward conversion and reverse transform once per run.
module StsReverseRoundTripData
  class << self
    def profile
      @profile ||= Metanorma::Document::Sts::Profile.new(
        name: :sts_reverse_round_trip,
        reader_class: StsReverseRoundTripFixture::Root,
      )
    end

    def sts_xml
      @sts_xml ||= forward_convert
    end

    def forward_convert
      Metanorma::Document::Sts::Profiles.register(profile)
      Metanorma::Document::Sts.convert(
        StsReverseRoundTripFixture::PRESENTATION_XML, profile: profile
      )
    ensure
      Metanorma::Document::Sts::Profiles.delete(profile.name)
    end

    def result
      @result ||= Metanorma::Document::Sts.reverse(sts_xml)
    end

    def document
      @document ||= Nokogiri::XML(result).tap(&:remove_namespaces!)
    end
  end
end

# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Document::Sts::Reverse do
  let(:document) { StsReverseRoundTripData.document }

  it "round-trips the document title" do
    expect(document.at_xpath("//bibdata/title").text)
      .to include("Round Trip Sample")
  end

  it "round-trips the document identifier" do
    expect(document.at_xpath("//bibdata/docidentifier").text)
      .to include("ISO 9:2024")
  end

  it "round-trips a section title" do
    titles = document.xpath("//sections/clause/title").map(&:text)

    expect(titles.map(&:strip)).to include("Scope")
  end

  it "round-trips the second section title" do
    titles = document.xpath("//sections/clause/title").map(&:text)

    expect(titles.map(&:strip)).to include("Terms and definitions")
  end

  it "round-trips the paragraph text" do
    expect(document.at_xpath("//sections/clause/p").text)
      .to include("Widgets,")
  end

  it "round-trips the strong run" do
    expect(document.xpath("//sections/clause/p/strong").map(&:text))
      .to include("term")
  end

  it "round-trips the xref target" do
    xref = document.at_xpath("//sections/clause/p/xref")

    expect(xref.attributes["target"].value).to eq("_scope")
  end
end
