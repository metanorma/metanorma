require "spec_helper"

# A flavor that reads a body-derived metadata value in its info override
module MetadataShell
  class PresentationXMLConvert < Metanorma::Presentation::XMLConvert
    def info(isoxml, out)
      @meta.set(:errata, !isoxml.at(ns("//errata")).nil?)
      super
    end
  end
end

# The metadata shell: every @meta.* lookup runs against the header only
# (INFO_EXCLUDED_SECTIONS are dropped), so a value that lives in the body
# is read in the flavor's info override, which receives the full document.
RSpec.describe "the metadata shell" do
  let(:input) do
    <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata type="standard">
          <title language="en" type="main">Shell</title>
        </bibdata>
        <sections>
          <clause id="A"><fmt-title>Scope</fmt-title>
            <errata id="E"><p>Erratum.</p></errata>
          </clause>
        </sections>
      </iso-standard>
    XML
  end

  it "hands a flavor's info override the full document" do
    convert = MetadataShell::PresentationXMLConvert.new({})
    docxml, = convert.convert_init(input, "test", true)

    expect(convert.info(docxml, nil)[:errata]).to be(true)
  end

  it "keeps the body out of the header-only lookups" do
    convert = Metanorma::Presentation::XMLConvert.new({})
    docxml, = convert.convert_init(input, "test", true)

    expect(convert.info(docxml, nil)[:errata]).to be_nil
  end
end
