# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Presentation do
  # ISO 2533's table profile: six significant digits in E notation.
  ISO_2533_ISO_6 = "group_digits='3',fraction_group_digits='3',decimal=',',group=' '," \
                   "fraction_group=' ',notation='e',digit_count='6',exponent_sign='plus',e=' '".freeze
  POSITIONAL = "group_digits='3',decimal=',',group=' ',notation='general'".freeze

  def render_numbers(values, number_format)
    stems = values.map do |value|
      '<stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML">' \
        "<mn data-metanorma-numberformat=\"#{number_format}\">#{value}</mn></math></stem>"
    end.join
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><title language="en">test</title></bibdata>
        <preface><p>#{stems}</p></preface>
      </iso-standard>
    INPUT
    output = Metanorma::Presentation::XMLConvert.new(presxml_options).convert("test", input, true)
    output.scan(%r{<semx element="stem"[^>]*>(.*?)</semx>}).flatten
  end

  it "keeps every coefficient digit of a positional decimal under an exponent notation" do
    expect(render_numbers(["216.65"], ISO_2533_ISO_6)).to eq(["2,166 50 +2"])
  end

  it "renders a value the same whatever encoding the source carries" do
    encodings = ["0.21665e3", "216.65", "216650e-3", "2.1665e2"]
    expect(render_numbers(encodings, ISO_2533_ISO_6)).to all(eq("2,166 50 +2"))
  end

  it "keeps the digits of negative coefficients and of other exponents" do
    expect(render_numbers(["-56.5", "1013.25", "0.00021665"], ISO_2533_ISO_6))
      .to eq(["-5,650 00 +1", "1,013 25 +3", "2,166 50 -4"])
  end

  it "keeps the source's fraction width for positional rendering" do
    expect(render_numbers(["216.65", "216.6500", "1013.25"], POSITIONAL))
      .to eq(["216,65", "216,6500", "1 013,25"])
  end

  it "keeps a fraction the source carries through its exponent" do
    expect(render_numbers(["5e-1", "216650e-3", "1000", "1e3"], POSITIONAL))
      .to eq(["0,5", "216,65", "1 000", "1 000"])
  end

  it "drops the source's fraction width when a large value turns to scientific notation" do
    large = "#{POSITIONAL},large_notation='scientific',large_notation_max='1e6'"
    rendered = render_numbers(["1650000.5", "16500.5"], large)
    expect(rendered.last).to eq("16 500,5")
    expect(rendered.first).to include("1,6500005")
  end

  it "honours a precision the format states itself under an exponent notation" do
    stated = "group_digits='3',decimal=',',group=' ',notation='e',precision='2'"
    expect(render_numbers(["216.65"], stated)).to eq(["2,16e2"])
  end
end
