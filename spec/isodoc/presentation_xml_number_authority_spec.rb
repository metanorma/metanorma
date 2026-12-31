require "spec_helper"

RSpec.describe Metanorma::Presentation::XMLConvert do
  # Number authorities (isodoc#969, plurimath#657): the opt-in publication
  # conventions of ISO 80000-1, ITU, SI Brochure and the ISO 2533 formats,
  # selected per document (number-authority) or per mn (authority=, with
  # format= naming a format the authority declares). Unset, nothing changes.
  def converted(options, input)
    strip_guid(described_class.new(options.merge(presxml_options))
      .convert("test", input, true))
      .sub(%r{<localized-strings>.*</localized-strings>}m, "")
  end

  def rendered_numbers(output)
    output.scan(%r{<semx element="stem" source="_">([^<]*)</semx>}).flatten
  end

  let(:input) do
    <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata><title language="en">test</title><language>en</language></bibdata>
      <preface><p>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn>60007.12345</mn></math></stem>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="authority=itu">1234567.891</mn></math></stem>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="authority=iso-2533,format=iso-5">32232.232</mn></math></stem>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="hanging=fold,group_digits=3,group= ">1234</mn></math></stem>
      </p></preface></iso-standard>
    INPUT
  end

  it "renders per the mn's authority and named format, and the new grouping options" do
    expect(rendered_numbers(converted({}, input)))
      .to eq(["60,007.12345", "1'234'567.891", "3,223 2 +4", "1234"])
  end

  it "applies the document authority and its format to numbers without their own options" do
    expect(rendered_numbers(converted({ number_authority: "iso-80000-1" }, input)))
      .to eq(["60 007,123 45", "1'234'567.891", "3,223 2 +4", "1234"])
    expect(rendered_numbers(converted(
      { number_authority: "iso-2533", number_authority_format: "nodecimal" }, input,
    )).first).to eq("60 007")
  end

  it "keeps the per-number options above the document authority" do
    input2 = input.sub("authority=itu", "decimal=.")
    expect(rendered_numbers(converted({ number_authority: "itu" }, input2))[1]).to eq("1'234'567.891")
    expect(rendered_numbers(converted({ number_authority: "iso-80000-1" }, input2))[1]).to eq("1 234 567.891")
  end

  it "classifies the new plurimath options without warning" do
    expect(described_class::NUMBERFORMAT_INTEGER).to include(:secondary_group_digits, :minimum_grouping_digits)
    expect(described_class::NUMBERFORMAT_SYMBOL).to include(:hanging)
    expect(described_class::NUMBERFORMAT_KNOWN).to include(:authority, :format)
  end

  # isodoc#976: the AsciiMath duplicate of a stem feeds the text outputs,
  # and its formula numbers follow the same authority as text numbers.
  # Unset, the duplicate stays the raw parse.
  it "typesets formula numbers in the converted syntax under the authority" do
    stem = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata><title language="en">test</title><language>en</language></bibdata>
      <preface><p>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mfrac><mn>60007.12345</mn><mn>2</mn></mfrac></math></stem>
      </p></preface></iso-standard>
    INPUT
    asciimath = lambda do |options|
      converted(options, stem).scan(%r{<asciimath>([^<]*)</asciimath>}).flatten
    end
    expect(asciimath.call({})).to eq(["frac(60007.12345)(2)"])
    expect(asciimath.call({ number_authority: "iso-80000-1" }))
      .to eq(["frac(60 007,123 45)(2)"])
    # ISO 2533 typesets every exponent with its sign, the zero one included
    # (plurimath#678: `exponent_sign: :plus` covers a zero exponent since 0.12.9).
    expect(asciimath.call({ number_authority: "iso-2533",
                            number_authority_format: "iso-5" }))
      .to eq(["frac(6,000 7 +4)(2,000 0 +0)"])
  end
end
