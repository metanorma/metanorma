require "spec_helper"

RSpec.describe "deeply nested sections in xref generation" do
  it "anchors assets without overflowing the Ruby stack" do
    depth = 5_000
    xml = +'<iso-standard xmlns="http://riboseinc.com/isoxml"><sections>'
    depth.times do |i|
      xml << "<clause id='c#{i}'><title>Clause</title>" \
             "<p id='p#{i}'>text</p>"
    end
    depth.times { xml << "</clause>" }
    xml << "</sections></iso-standard>"

    xrefs = new_xrefs.parse_inclusions(assets: true)
    expect { xrefs.parse(Nokogiri::XML(xml)) }.not_to raise_error
    expect(xrefs.get).not_to be_empty
  end
end
