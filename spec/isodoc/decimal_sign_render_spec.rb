require "spec_helper"

# metanorma#1705: the document's resolved decimal sign configures the
# number renderer's `decimal` symbol; unset, the renderer is untouched.
RSpec.describe "the document decimal sign in the number renderer" do
  let(:input) do
    <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata>
          <title language="en">test</title>
        </bibdata>
        <preface>
          <p>
            <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn>30000.5</mn></math></stem>
          </p>
        </preface>
      </iso-standard>
    INPUT
  end

  def rendered(options = {})
    doc = Moxml.new(:leptris).parse(
      Metanorma::Presentation::XMLConvert.new(options).convert("test", input, true),
    )
    ns = { "m" => "http://riboseinc.com/isoxml" }
    doc.at("//m:semx[@element = 'stem']", ns).text
  end

  it "renders the point unchanged when no sign is configured" do
    # the default en-US symbols: grouping comma + decimal point
    expect(rendered).to eq "30,000.5"
  end

  it "renders the comma when the document's resolved sign is comma" do
    # the decimal byte merges over the locale symbols: the group
    # separator stays, the decimal becomes the comma
    expect(rendered({ number_decimal_sign: "," })).to eq "30,000,5"
  end

  it "renders the point when the document's resolved sign is point" do
    expect(rendered({ number_decimal_sign: "." })).to eq "30,000.5"
  end
end
