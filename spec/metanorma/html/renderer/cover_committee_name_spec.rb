# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Cover committee name" do
  def committee(subdivision)
    bibdata = Metanorma::Standoc::Document::Metadata::StandardBibData
      .from_xml(<<~XML)
        <bibdata type="standard"><contributor><role type="author"/>
          <organization><name>Example Org</name>#{subdivision}</organization>
        </contributor></bibdata>
      XML
    Metanorma::Html::StandardRenderer.new.cover_tc_name(bibdata)
  end

  it "reads the committee name from the parsed model" do
    name = "<subdivision type='Committee'><name>Pond committee</name>" \
           "</subdivision>"

    expect(committee(name)).to eq("Pond committee")
  end

  it "has none without a subdivision" do
    expect(committee("")).to be_nil
  end
end
