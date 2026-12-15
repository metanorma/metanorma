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

  it "warns once about an unanchored xref without fetching" do
    expect(unanchored_xref_verdict).to eq([false, false, false, true, 1, true])
  end

  it "still resolves a bibitem-backed citation" do
    expect(bibitem_citation_resolves?).to be(true)
  end

  it "reports a mangled-URN target as a target, not a docid" do
    expect(mangled_urn_verdict).to eq([true, false, true, 1])
  end
end
