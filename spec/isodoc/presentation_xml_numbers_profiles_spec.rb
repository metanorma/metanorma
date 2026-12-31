require "spec_helper"

RSpec.describe Metanorma::Presentation::XMLConvert do
  def converted(input, options = {})
    described_class.new(options.merge(presxml_options))
      .convert("test", input, true)
  end

  def rendered_numbers(output)
    moxml_tree(output).xpath(
      "//*[local-name()='semx'][@element='stem']",
    ).map(&:text)
  end

  it "formats the PDFA base-conversion profiles with matching padding widths" do
    input = <<~'INPUT'
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata><title language="en">test</title><language>en</language></bibdata>
      <preface><p>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="base='16',base_postfix='h',group_digits='2',group='h ',padding_digits='2',padding_group_digits='2',hex_capital='true',significant='2'">23</mn></math></stem>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="base='16',base_postfix='h',group_digits='2',group='h ',padding_digits='2',padding_group_digits='2',hex_capital='true',significant='2'">123456</mn></math></stem>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="base='2',base_postfix='b',group_digits='4',group=' ',padding_group_digits='4',significant='4'">23</mn></math></stem>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="base='16',base_prefix='0x',group_digits='2',group=' 0x',padding_group_digits='2',hex_capital='true',significant='2'">23456</mn></math></stem>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="base='8',base_prefix='\',group_digits='3',group='\',padding_group_digits='3',significant='3'">23456</mn></math></stem>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="base='2',base_postfix='b',group_digits='4',group=' ',padding_group_digits='4',significant='4'">23456</mn></math></stem>
      </p></preface></iso-standard>
    INPUT
    expect(rendered_numbers(converted(input))).to eq(
      ["17h", "01h E2h 40h", "0001 0111b", "0x5B 0xA0",
       "\\055\\640", "0101 1011 1010 0000b"],
    )
  end

  it "reports invalid number format profiles as presentation diagnostics" do
    log = Metanorma::Utils::Log.new
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata><title language="en">test</title><language>en</language></bibdata>
      <preface><p>
      <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="padding_digits='2',padding_group_digits='3',significant='2'">123456</mn></math></stem>
      </p></preface></iso-standard>
    INPUT
    output = nil
    expect do
      output = converted(input, log: log)
    end.to output(/Number formatting failed/).to_stderr
    diagnostic = log.diagnostics.find { |d| d.rule_id == "ISODOC_2" }
    expect(diagnostic).to have_attributes(
      stage: "presentation", severity: 1, policy: "error",
      message: include("Number formatting failed")
    )
    expect(rendered_numbers(output)).to eq(["123456"])
  end

  it "classifies padding width options as integers" do
    expect(described_class::NUMBERFORMAT_INTEGER)
      .to include(:padding_digits, :padding_group_digits)
  end
end
