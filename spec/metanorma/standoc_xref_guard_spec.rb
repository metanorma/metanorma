require "spec_helper"

RSpec.describe Metanorma::Standoc, type: :validation do
  def mangled_urn
    "urn_iso_std_iso_10303_-2_ed-1_en_tech_ACTIVITY_MIM_" \
      "tech_ACTIVITY_MIM_ACTIVITY_MIM"
  end

  def capture_stdout
    original = $stdout
    $stdout = StringIO.new
    yield
    $stdout.string
  ensure
    $stdout = original
  end

  def convert_capturing(input)
    log = Metanorma::Utils::Log.new
    xml = nil
    warning = capture_stdout do
      xml = Asciidoctor.convert(input, OPTIONS[0].merge(log: log))
    end
    [xml, log.messages, warning]
  end

  def unresolved_message?(messages, target)
    messages.any? do |m|
      m[:error_id] == "STANDOC_75" &&
        m[:error].include?("Unresolved cross-reference target(s): #{target}")
    end
  end

  def unanchored_xref_verdict
    xml, messages, warning = convert_capturing(
      "#{ASCIIDOC_BLANK_HDR}\n== Clause\n\n<<no-such-anchor>>",
    )
    [xml.include?("<fetched"), xml.include?("<bibitem"),
     xml.include?("<eref "), unresolved_message?(messages, "no-such-anchor"),
     warning.scan("no-such-anchor").size,
     warning.include?("unresolved cross-reference target(s)")]
  end

  def bibitem_citation_resolves?
    input = "#{ASCIIDOC_BLANK_HDR}\n<<iso216>>\n\n[bibliography]\n" \
            "== Bibliography\n\n* [[[iso216,ISO 216]]]\n"
    xml = Moxml.new(:leptris).parse(Asciidoctor.convert(input, *OPTIONS))
    ns = { "s" => "https://www.metanorma.org/ns/standoc" }
    eref = xml.at("//s:eref[@bibitemid = 'iso216']", ns)
    eref&.[]("citeas").to_s.include?("ISO") &&
      !xml.at("//s:bibitem[@anchor = 'iso216']", ns).nil?
  end

  def mangled_urn_verdict
    input = "#{ASCIIDOC_BLANK_HDR}\n[.source]\n" \
            "<<#{mangled_urn},tech_ACTIVITY_MIM_ACTIVITY_MIM>>\n"
    _xml, messages, warning = convert_capturing(input)
    [unresolved_message?(messages, mangled_urn),
     messages.any? { |m| m[:error].include?("ISO 10303-2") },
     warning.include?(mangled_urn),
     warning.scan("unresolved cross-reference").size]
  end

  def term_source_boilerplate_verdict
    input = <<~ADOC
      #{ASCIIDOC_BLANK_HDR}
      == Terms and definitions

      [source=iso216]
      === Terms and definitions

      ==== Term
      Definition.

      [bibliography]
      == Bibliography

      * [[[iso216,ISO 216]]]
    ADOC
    _xml, messages, warning = convert_capturing(input)
    [warning.include?("unresolved cross-reference target(s): iso216"),
     unresolved_message?(messages, "iso216")]
  end

  def pubid_parses
    require "pubid"
    parsed = []
    allow(Pubid).to receive(:parse).and_wrap_original do |parse, target|
      parsed << target
      parse.call(target)
    end
    parsed
  end

  # tracks each target in turn, looking a reference code up after each one,
  # so the candidate list is rebuilt every time
  def parses_while_tracking(*targets)
    parsed = pubid_parses
    converter = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    targets.each do |target|
      converter.track_xref_target(target)
      converter.unresolved_xref_code?("ISO 216")
    end
    converter.record_unresolved_xref_targets(targets)
    converter.unresolved_xref_code?("ISO 216")
    parsed
  end

  it "parses each distinct xref target only once, failed parses included" do
    expect(parses_while_tracking("no:such-identifier", "ISO 9001:2015"))
      .to eq(["no:such-identifier", "ISO 9001:2015"])
  end

  it "does not parse an express: target, which is never an identifier" do
    expect(parses_while_tracking("express:representation_schema")).to eq([])
  end

  it "still treats an express: target as unresolved by its literal code" do
    converter = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    converter.track_xref_target("express:representation_schema")
    expect(converter.unresolved_xref_code?("express:representation_schema"))
      .to be(true)
  end

  it "still parses URN and publisher identifier targets" do
    targets = ["urn_iso_std_iso_9001", "urn:iso:std:iso:9001",
               "ISO 9001:2015", "IEC 60050:2011"]
    expect(parses_while_tracking(*targets))
      .to include("urn:iso:std:iso:9001", "ISO 9001:2015", "IEC 60050:2011")
  end

  it "warns once about an unanchored xref without fetching" do
    expect(unanchored_xref_verdict).to eq([false, false, false, true, 1, true])
  end

  it "still resolves a bibitem-backed citation" do
    expect(bibitem_citation_resolves?).to be(true)
  end

  it "reports a mangled-URN target as a target, not a docid" do
    expect(mangled_urn_verdict).to eq([true, false, true, 1])
  end

  it "does not report the generated term-source boilerplate xref" do
    expect(term_source_boilerplate_verdict).to eq([false, false])
  end
end
