require "spec_helper"

# The flavour's separator symbols (metanorma-iso's override), on a real
# subclass: named so the converter's class-name derivation resolves.
module Metanorma
  module Presentation
    class UncertaintyFlavouredConvert < XMLConvert
      def number_formatter_symbols
        { decimal: ",", group: "&#x160;", fraction_group: "&#x160;" }
      end
    end
  end
end

# Measurement-uncertainty payloads (isodoc#1008): the digits of a number
# under a plurimath uncertainty marker are the statement — the GUM concise
# form 1.230(4) means u = 0.004 through its decimal-place alignment,
# validated on parse — so no digit budget reaches them: not the mn's own
# options, not the document authority's, not a named authority format's.
# Separators still localise.
RSpec.describe Metanorma::Presentation::XMLConvert do
  def converted(options, input, klass = described_class)
    strip_guid(klass.new(options.merge(presxml_options))
      .convert("test", input, true))
      .sub(%r{<localized-strings>.*</localized-strings>}m, "")
  end

  # The rendered XML of each stem, in document order.
  def stem_xml(output)
    output.scan(%r{<semx element="stem" source="_">(.*?)</semx>}).flatten
  end

  # The digit sequence of every <mn> in a stem's rendered XML: what the
  # payload must keep, whatever the separators became.
  def digit_sequences(xml)
    xml.scan(%r{<mn[^>]*>([^<]*)</mn>}).flatten.map { |n| n.gsub(/[^0-9]/, "") }
  end

  # One stem per payload shape, then a control number outside any marker.
  let(:concise) do
    '<stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML">' \
      '<mrow intent="standard-uncertainty:concise(1.230,0.004)"><mn>1.230</mn>' \
      '<mrow><mo>(</mo><mn>4</mn><mo>)</mo></mrow></mrow></math></stem>'
  end
  let(:expanded) do
    '<stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML">' \
      '<mrow intent="expanded-uncertainty(100.02147,0.00079,2)"><mrow><mo>(</mo>' \
      '<mn>100.02147</mn><mo>±</mo><mn>0.00079</mn><mo>)</mo></mrow><mo>,</mo>' \
      '<mi>k</mi><mo>=</mo><mn>2</mn></mrow></math></stem>'
  end
  let(:stamped_payload) do
    '<stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML">' \
      '<mrow intent="standard-uncertainty(1.230,0.004)">' \
      '<mn data-metanorma-numberformat="significant=2">1.230</mn>' \
      '<mrow><mo>(</mo><mn>0.004</mn><mo>)</mo></mrow></mrow></math></stem>'
  end
  let(:control) do
    '<stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML">' \
      "<mn>100.02147</mn></math></stem>"
  end
  let(:input) do
    <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata><title language="en">test</title><language>en</language></bibdata>
      <preface><p>#{concise}#{expanded}#{stamped_payload}#{control}</p></preface></iso-standard>
    INPUT
  end
  # Every payload's digit sequences, stem by stem: what must survive any
  # options, in plain digits.
  let(:payload_digits) { [%w(1230 4), %w(10002147 000079 2), %w(1230 0004)] }

  def expect_payloads_intact(stems)
    expect(stems.map { |s| digit_sequences(s) }.first(3)).to eq(payload_digits)
    expect(stems[0]).to include('intent="standard-uncertainty:concise(1.230,0.004)"')
    expect(stems[1]).to include('intent="expanded-uncertainty(100.02147,0.00079,2)"')
  end

  it "keeps every payload's digits and the markers themselves" do
    expect_payloads_intact(stem_xml(converted({}, input)))
  end

  it "lets no digit budget through: not the authority's, not the mn's own" do
    stems = stem_xml(converted(
                       { number_authority: "iso-2533", number_authority_format: "iso-5" },
                       input,
                     ))

    expect_payloads_intact(stems)
    # The expanded payload's separators localise; the control, outside any
    # marker, takes the iso-5 budget.
    expect(stems[1]).to include("100,021")
    expect(stems[3]).to match(/[, ]\d \+\d/)
  end

  it "localises the separators and nothing else under a flavour's symbols" do
    stems = stem_xml(converted({}, input, Metanorma::Presentation::UncertaintyFlavouredConvert))

    expect_payloads_intact(stems)
    expect(stems[0]).to include("<mn>1,230</mn>")
  end
end
