require "spec_helper"

RSpec.describe Metanorma::Standoc do
  let(:ns) { { "s" => "https://www.metanorma.org/ns/standoc" } }

  def converted(doc)
    Moxml.new(:leptris).parse(Asciidoctor.convert(doc, *OPTIONS))
  end

  it "parses the nostatus() reference flag into the bibitem",
     :aggregate_failures do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [bibliography]
      == Bibliography

      * [[[iso1,nostatus(ABC)]]] _Standard_
      * [[[iso2,nostatus=true,code=XYZ]]] _Standard_
      * [[[iso3,ABC]]] _Standard_
    INPUT
    doc = converted(input)
    expect(doc.at("//s:bibitem[@anchor = 'iso1']", ns)["suppress_status_note"])
      .to eq("true")
    expect(doc.at("//s:bibitem[@anchor = 'iso2']", ns)["suppress_status_note"])
      .to eq("true")
    expect(doc.at("//s:bibitem[@anchor = 'iso3']", ns)["suppress_status_note"])
      .to be_nil
  end
end
