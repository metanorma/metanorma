# frozen_string_literal: true

require "spec_helper"

RSpec.describe IsoDoc::PresentationXMLConvert do
  def build_converter(lang: "en")
    conv = described_class.new({})
    conv.convert_init(
      <<~XML,
        <iso-standard xmlns="http://riboseinc.com/isoxml">
          <bibdata><language>#{lang}</language><script>Latn</script></bibdata>
          <sections/>
        </iso-standard>
      XML
      "test",
      false,
    )
    conv
  end

  it "reuses parsed config and NumberFormatter across repeated format strings without mutating options" do
    conv = build_converter
    opts = +"group_digits='3',decimal=',',group=' ',notation='general'"
    original_opts = opts.dup

    cfg1 = conv.explicit_number_format_config(opts, :en)
    cfg2 = conv.explicit_number_format_config(opts, :en)

    expect(cfg2).to equal(cfg1)
    expect(opts).to eq(original_opts)

    doc = Nokogiri::XML(<<~XML)
      <root xmlns:m="http://www.w3.org/1998/Math/MathML">
        <m:mn>12345.67</m:mn>
        <m:mn>9876543.21</m:mn>
      </root>
    XML
    mns = doc.xpath("//m:mn", "m" => "http://www.w3.org/1998/Math/MathML")
    expect(conv.explicit_number_formatter(mns[0], :en, opts)).to eq("12 345,67")
    expect(conv.explicit_number_formatter(mns[1], :en, opts)).to eq("9 876 543,21")
  end

  it "does not leak large_notation overrides between numbers sharing a cached config" do
    conv = build_converter
    opts = "group_digits='3',decimal=',',group=' ',notation='general',large_notation='scientific'"
    doc = Nokogiri::XML(<<~XML)
      <root xmlns:m="http://www.w3.org/1998/Math/MathML">
        <m:mn>12345678</m:mn>
        <m:mn>1234.5</m:mn>
      </root>
    XML
    mns = doc.xpath("//m:mn", "m" => "http://www.w3.org/1998/Math/MathML")
    large = conv.explicit_number_formatter(mns[0], :en, opts)
    normal = conv.explicit_number_formatter(mns[1], :en, opts)

    expect(large).to include("10^")
    expect(normal).to eq("1 234,5")
  end

  it "handles both plain-text and superscript numerals in maths_just_numeral" do
    input = <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>en</language><script>Latn</script></bibdata>
        <sections>
          <clause id="A">
            <p>
              <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="group_digits='3',group=' '">12345</mn></math></stem>
              <stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mn data-metanorma-numberformat="notation='scientific'">1234567</mn></math></stem>
            </p>
          </clause>
        </sections>
      </iso-standard>
    XML
    pres = described_class.new({}).convert("test", input, true)
    doc = Nokogiri::XML(pres)
    fmt_stems = doc.xpath("//*[local-name()='fmt-stem']")
    expect(fmt_stems[0].text.strip).to eq("12 345")
    expect(fmt_stems[1].at(".//*[local-name()='sup']")&.text).to eq("6")
  end
end
