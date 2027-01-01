require "spec_helper"
require "fileutils"
require_relative "support/helpers"

RSpec.describe Metanorma::Utils do
  # The diagnostics in the log's <basename>.diagnostics.json report, as
  # [rule_id, severity, message, context, node_anchor, node_id, line].
  def reported(log)
    Dir.mktmpdir do |dir|
      path = log.write_diagnostics(File.join(dir, "log"))
      JSON.parse(File.read(path, encoding: "utf-8"))["diagnostics"].map do |d|
        [d["rule_id"], d["severity"], d["message"], d["context"],
         d["node_anchor"], d["node_id"], d.dig("source_span", "line")]
      end
    end
  end

  describe "log report" do
    let(:dir) { Dir.mktmpdir("log-report") }
    let(:basename) { File.join(dir, "doc") }
    let(:log) do
      Metanorma::Utils::Log.new(
        A: { error: "Message 1", severity: 1, category: "Category 1" },
      ).tap { |l| l.add("A", nil, display: false) }
    end

    after { FileUtils.rm_rf(dir) }

    it "has no err.html writer" do
      %i(write save_to log_hdr write_key write_entry mapid).each do |m|
        expect(log).not_to respond_to(m)
      end
    end

    it "keeps the console message table" do
      expect(log.display_messages)
        .to eq "Category 1:\n\tA           : Message 1"
    end

    it "returns the path of <basename>.diagnostics.json" do
      expect(log.write_diagnostics(basename))
        .to eq File.join(dir, "doc.diagnostics.json")
    end

    it "writes the diagnostics into the report" do
      log.write_diagnostics(basename)
      expect(JSON.parse(File.read("#{basename}.diagnostics.json")))
        .to include("document" => "doc",
                    "diagnostics" => [a_hash_including("rule_id" => "A",
                                                       "policy" => "error")])
    end

    it "writes the report in the basename's directory" do
      FileUtils.mkdir_p(File.join(dir, "spec"))
      log.write_diagnostics(File.join(dir, "spec", "log1"))
      expect(File).to exist(File.join(dir, "spec", "log1.diagnostics.json"))
    end

    it "writes no err.html" do
      log.write_diagnostics(basename)
      expect(Dir.children(dir)).to eq ["doc.diagnostics.json"]
    end

    it "prints the diagnostics to stderr" do
      expect { log.write_diagnostics(basename) }
        .to output("validation:\n  [error] A - Message 1\n" \
                   "1 error, 0 warnings\n").to_stderr
    end

    it "prints nothing when there are no diagnostics" do
      expect { Metanorma::Utils::Log.new.write_diagnostics(basename) }
        .not_to output.to_stderr
    end
  end

  # not testing Asciidoctor log extraction here
  it "generates log" do
    class WithId
      attr_accessor :id, :parent

      def to_s
        "ID: #{@id}"
      end
    end

    class WithLineno
      attr_accessor :lineno

      def to_s
        "Line: #{@lineno}"
      end
    end

    class WithLine
      attr_accessor :line_number

      def to_s
        "Line: #{@line_number}"
      end
    end

    id1 = WithId.new
    id2 = WithId.new
    id2.id = "B"
    id2.parent = id1
    id3 = WithId.new
    id3.parent = id1

    li1 = WithLineno.new
    li1.lineno = "12"
    li2 = WithLineno.new
    li3 = WithLine.new
    li3.line_number = "13"
    li4 = WithLine.new

    messages = {
      "FLAVOR_3": { error: "Message 1", severity: 0, category: "Category 1" },
      "BMX_44": { error: "Message 2", severity: 1, category: "Category 1" },
      "FLAVOR_5": { error: "Message 3", severity: 2, category: "Category 2" },
      "FLAVOR_10": { error: "Message 4", severity: 0, category: "Category 2" },
      "FLAVOR_1": { error: "Message 5 :: Context", severity: 1,
                    category: "Category 2" },
      "BMX_4": { error: "Message 6", severity: 1, category: "Category 2" },
      "BMX_3": { error: "Message 6.1", severity: 2, category: "Category 3" },
      "FLAVOR_2": { error: "Message 6.2", severity: 2, category: "Category 3" },
      "FLAVOR_50": { error: "Message 6.3", severity: 2,
                     category: "Category 3" },
      "FLAVOR_49": { error: "XML Line 1212:40, Message 7.1", severity: 2,
                     category: "Category 4" },
      "FLAVOR_48": { error: "Message 7.2", severity: 2,
                     category: "Category 4" },
      "FLAVOR_47": { error: "Message 7.3", severity: 2,
                     category: "Category 4" },
      "FLAVOR_46": { error: "Message 7.4", severity: 2,
                     category: "Category 4" },
    }

    xml = Nokogiri::XML(<<~INPUT)
      <xml>
      <a>
      <b id="xyz">
      c
      </b>
      <c id="abc" anchor="Löwe"/>
      </a></xml>
    INPUT
    log = Metanorma::Utils::Log.new(messages)
    log.add("FLAVOR_3", nil)
    log.add("BMX_44", "node")
    log.add("FLAVOR_5", xml.at("//xml/a/b").remove)
    log.add("FLAVOR_10", xml.at("//xml/a"))
    log.add("FLAVOR_1", xml.at("//xml/a"))
    log.add("BMX_4", xml.at("//xml/a/c"))
    log.add("BMX_3", id1)
    log.add("FLAVOR_2", id2)
    log.add("FLAVOR_50", id3)
    log.add("FLAVOR_49", li1)
    log.add("FLAVOR_48", li2)
    log.add("FLAVOR_47", li3)
    log.add("FLAVOR_46", li4)
    expect(log.abort_messages).to eq ["Message 1", "Message 4"]
    expect(log.messages).to eq [
      { error_id: "FLAVOR_3", location: "", severity: 0, error: "Message 1",
        context: "", line: "000000", anchor: nil, id: nil },
      { error_id: "BMX_44", location: "node", severity: 1,
        error: "Message 2", context: nil, line: "000000", anchor: nil, id: nil },
      { error_id: "FLAVOR_5", location: "ID xyz", severity: 2,
        error: "Message 3", context: "<b id=\"xyz\">\nc\n</b>", line: "000003", anchor: nil, id: "xyz" },
      { error_id: "FLAVOR_10", location: "", severity: 0, error: "Message 4",
        context: "<a>\n\n<c id=\"abc\" anchor=\"L&#xF6;we\"/>\n</a>", line: "000002", anchor: nil, id: nil },
      { error_id: "FLAVOR_1", location: "", severity: 1, error: "Message 5",
        context: "Context", line: "000002", anchor: nil, id: nil },
      { error_id: "BMX_4", location: "ID Löwe", severity: 1, error: "Message 6",
        context: "<c id=\"abc\" anchor=\"L&#xF6;we\"/>", line: "000006", anchor: "Löwe", id: "abc" },
      { error_id: "BMX_3", location: "", severity: 2, error: "Message 6.1",
        context: "ID: ", line: "000000", anchor: nil, id: nil },
      { error_id: "FLAVOR_2", location: "ID B", severity: 2,
        error: "Message 6.2", context: "ID: B", line: "000000", anchor: nil, id: nil },
      { error_id: "FLAVOR_50", location: "", severity: 2,
        error: "Message 6.3", context: "ID: ", line: "000000", anchor: nil, id: nil },
      { error_id: "FLAVOR_49", location: "Asciidoctor Line 000012",
        severity: 2, error: "XML Line 1212:40, Message 7.1", context: "Line: 12", line: "1212", anchor: nil, id: nil },
      { error_id: "FLAVOR_48", location: "??", severity: 2,
        error: "Message 7.2", context: "Line: ", line: "000000", anchor: nil, id: nil },
      { error_id: "FLAVOR_47", location: "XML Line 000013", severity: 2,
        error: "Message 7.3", context: "Line: 13", line: "000013", anchor: nil, id: nil },
      { error_id: "FLAVOR_46", location: "??", severity: 2,
        error: "Message 7.4", context: "Line: ", line: "000000", anchor: nil, id: nil },
    ]
    output = <<~OUTPUT
      Category 1:
      \tBMX_44      : Message 2
      \tFLAVOR_3    : Message 1

      Category 2:
      \tBMX_4       : Message 6
      \tFLAVOR_1    : Message 5 :: Context
      \tFLAVOR_5    : Message 3
      \tFLAVOR_10   : Message 4

      Category 3:
      \tBMX_3       : Message 6.1
      \tFLAVOR_2    : Message 6.2
      \tFLAVOR_50   : Message 6.3

      Category 4:
      \tFLAVOR_46   : Message 7.4
      \tFLAVOR_47   : Message 7.3
      \tFLAVOR_48   : Message 7.2
      \tFLAVOR_49   : XML Line 1212:40, Message 7.1
    OUTPUT
    expect(log.display_messages).to be_xml_equivalent_to output.strip
    expect(reported(log)).to eq [
      ["FLAVOR_3", 0, "Message 1", "", nil, nil, nil],
      ["BMX_44", 1, "Message 2", nil, nil, nil, nil],
      ["FLAVOR_5", 2, "Message 3", "<b id=\"xyz\">\nc\n</b>", nil, "xyz", 3],
      ["FLAVOR_10", 0, "Message 4",
       "<a>\n\n<c id=\"abc\" anchor=\"L&#xF6;we\"/>\n</a>", nil, nil, 2],
      ["FLAVOR_1", 1, "Message 5", "Context", nil, nil, 2],
      ["BMX_4", 1, "Message 6", "<c id=\"abc\" anchor=\"L&#xF6;we\"/>",
       "Löwe", "abc", 6],
      ["BMX_3", 2, "Message 6.1", "ID: ", nil, nil, nil],
      ["FLAVOR_2", 2, "Message 6.2", "ID: B", "B", nil, nil],
      ["FLAVOR_50", 2, "Message 6.3", "ID: ", nil, nil, nil],
      ["FLAVOR_49", 2, "XML Line 1212:40, Message 7.1", "Line: 12",
       nil, nil, 1212],
      ["FLAVOR_48", 2, "Message 7.2", "Line: ", nil, nil, nil],
      ["FLAVOR_47", 2, "Message 7.3", "Line: 13", nil, nil, 13],
      ["FLAVOR_46", 2, "Message 7.4", "Line: ", nil, nil, nil],
    ]
  end

  it "log non-existent error" do
    begin
      log = Metanorma::Utils::Log.new(
        "A": { error: "Message 1", severity: 0, category: "Category 1" },
      )
      expect do
        log.add("B", nil)
      end.to raise_error(RuntimeError)
    rescue SystemExit, RuntimeError
    end

    begin
      log = Metanorma::Utils::Log.new(
        "A": { error: "Message 1", severity: 2, category: "Category 1" },
      )
      log.add_msg({
                    "B": { error: "Message 2", severity: 1,
                           category: "Category 2" },
                  })
      expect do
        log.add("A", nil)
        log.add("B", nil)
      end.not_to raise_error(SystemExit)
    rescue SystemExit, RuntimeError
    end
    expect(log.messages).to eq [
      { error_id: "A", location: "", severity: 2, error: "Message 1",
        context: "", line: "000000", anchor: nil, id: nil },
      { error_id: "B", location: "", severity: 1, error: "Message 2",
        context: "", line: "000000", anchor: nil, id: nil },
    ]
  end

  it "interpolates text in error messages" do
    log = Metanorma::Utils::Log.new(
      "A": { error: "A %s B %s", severity: 2, category: "Category 1" },
    )
    expect { log.add("A", nil) }
      .to output("Category 1: A  B \n").to_stderr
    expect(log.messages).to eq [
      { error_id: "A", location: "", severity: 2, error: "A  B ", context: "",
        line: "000000", anchor: nil, id: nil },
    ]
    expect(reported(log)).to eq [["A", 2, "A  B ", "", nil, nil, nil]]

    log = Metanorma::Utils::Log.new(
      "A": { error: "A %s B %s", severity: 2, category: "Category 1" },
    )
    expect { log.add("A", nil, display: true, params: ["foo", "bar"]) }
      .to output("Category 1: A foo B bar\n").to_stderr
    expect(log.messages).to eq [
      { error_id: "A", location: "", severity: 2, error: "A foo B bar",
        context: "", line: "000000", anchor: nil, id: nil },
    ]
    expect(reported(log)).to eq [["A", 2, "A foo B bar", "", nil, nil, nil]]

    log = Metanorma::Utils::Log.new(
      "A": { error: "A %s B %s", severity: 2, category: "Category 1" },
    )
    expect { log.add("A", nil, display: true, params: [nil, "bar"]) }
      .to output("Category 1: A  B bar\n").to_stderr
  end

  it "suppresses errors from screen display" do
    log = Metanorma::Utils::Log.new(
      "A": { error: "A", severity: 2, category: "Category 1" },
      "B": { error: "A", severity: 2, category: "Metanorma XML Syntax" },
      "C": { error: "A", severity: 2, category: "Relaton" },
    )
    expect { log.add("A", nil) }
      .to output("Category 1: A\n").to_stderr
    expect { log.add("A", nil, display: false) }
      .not_to output("Category 1: A\n").to_stderr
    expect { log.add("B", nil) }
      .not_to output("Metanorma XML Syntax: A\n").to_stderr
    expect { log.add("C", nil) }
      .not_to output("Relaton: A\n").to_stderr
    expect(reported(log)).to eq [
      ["A", 2, "A", "", nil, nil, nil],
      ["A", 2, "A", "", nil, nil, nil],
      ["B", 2, "A", "", nil, nil, nil],
      ["C", 2, "A", "", nil, nil, nil],
    ]
  end

  it "suppresses errors from log" do
    log = Metanorma::Utils::Log.new(
      "A1": { error: "A", severity: 1, category: "Category 1" },
      "A2": { error: "B", severity: 2, category: "Category 1" },
      "A3": { error: "C", severity: 3, category: "Category 1" },
      "A4": { error: "A", severity: 1, category: "Category 2" },
      "A5": { error: "B", severity: 2, category: "Category 2" },
      "A6": { error: "C", severity: 3, category: "Category 2" },
      "A7": { error: "A", severity: 1, category: "Category 3" },
      "A8": { error: "B", severity: 2, category: "Category 3" },
      "A9": { error: "C", severity: 3, category: "Category 3" },
      "A10": { error: "C", severity: 1, category: "Category 3" },
    )
    log.suppress_log = { severity: 2,
                         category: ["Category 1", "Category 2"],
                         error_ids: ["A10"] }
    expect { log.add("A1", nil) }
      .not_to output("Category 1: A\n").to_stderr
    expect { log.add("A2", nil) }
      .not_to output("Category 1: B\n").to_stderr
    expect { log.add("A3", nil) }
      .not_to output("Category 1: C\n").to_stderr
    expect { log.add("A4", nil) }
      .not_to output("Category 2: A\n").to_stderr
    expect { log.add("A5", nil) }
      .not_to output("Category 2: B\n").to_stderr
    expect { log.add("A6", nil) }
      .not_to output("Category 2: C\n").to_stderr
    expect { log.add("A7", nil) }
      .to output("Category 3: A\n").to_stderr
    expect { log.add("A8", nil) }
      .not_to output("Category 3: B\n").to_stderr
    expect { log.add("A9", nil) }
      .not_to output("Category 3: C\n").to_stderr
    expect { log.add("A10", nil) }
      .not_to output("Category 3: A\n").to_stderr
    expect(reported(log)).to eq [["A7", 1, "A", "", nil, nil, nil]]
  end

  it "deals with illegal characters in log" do
    log = Metanorma::Utils::Log.new(
      "A": { error: "é\xc2", severity: 2, category: "Category 1" },
    )
    log.add("A", nil)
    expect(reported(log)).to eq [["A", 2, "é\uFFFD", "", nil, nil, nil]]
  end

  it "deals with long strings in log" do
    log = Metanorma::Utils::Log.new(
      "A": { error: "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB",
             severity: 2, category: "Category 1" },
    )
    log.add("A",
            "ID AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA")
    expect(reported(log)).to eq [["A", 2, "B" * 48, nil, "A" * 54, nil, nil]]
  end

  it "deals with Mathml in log" do
    xml = Nokogiri::XML(<<~INPUT)
      <xml>
      <a>
      The number is <stem>
      <MathML xmlns="b">1</MathML>
      <latexmath>\\1</latexmath>
      </stem></a></xml>
    INPUT
    log = Metanorma::Utils::Log.new(
      "A": { error: "Message 3", severity: 2, category: "Category 2" },
    )
    log.add("A", xml.at("//xml/a"))
    expect(reported(log)).to eq [
      ["A", 2, "Message 3",
       "<a>\nThe number is <latexmath>\\1</latexmath></a>", nil, nil, 2],
    ]
  end

  it "filters log messages by location ranges" do
    # Create XML document with anchors and ids
    xml = Nokogiri::XML(<<~INPUT)
      <document>
        <section id="sec1" anchor="intro">
          <title id="title1">Introduction</title>
          <para id="para1" anchor="p1">First paragraph</para>
          <para id="para2" anchor="p2">Second paragraph</para>
        </section>
        <section id="sec2" anchor="main">
          <subsection id="subsec1" anchor="sub1">
            <para id="para3" anchor="p3">Nested paragraph</para>
            <para id="para4" anchor="p4">Another nested</para>
          </subsection>
          <para id="para5" anchor="p5">Main section para</para>
        </section>
        <section id="sec3" anchor="conclusion">
          <para id="para6" anchor="p6">Conclusion para</para>
        </section>
      </document>
    INPUT

    # Create messages with various categories and severities
    messages = {}
    (1..25).each do |i|
      error_id = "ERR#{'%02d' % i}"
      messages[error_id.to_sym] = {
        error: "Message #{i}",
        severity: i % 3,
        category: "Category #{(i % 3) + 1}",
      }
    end

    log = Metanorma::Utils::Log.new(messages)

    # Add messages to various locations
    # Messages in intro section (will be suppressed by first rule)
    log.add("ERR01", xml.at("//section[@anchor='intro']"))
    log.add("ERR02", xml.at("//para[@id='para1']"))
    log.add("ERR03", xml.at("//para[@id='para2']"))

    # Messages in main section, within sub1 to p5 range
    # (will be suppressed by second rule)
    log.add("ERR04", xml.at("//subsection[@anchor='sub1']"))
    log.add("ERR05", xml.at("//para[@id='para3']"))
    log.add("ERR06", xml.at("//para[@id='para4']"))
    log.add("ERR07", xml.at("//para[@id='para5']"))

    # Messages in conclusion section
    # (will be selectively suppressed by third rule)
    log.add("ERR08", xml.at("//section[@anchor='conclusion']")) # Type A error
    log.add("ERR09", xml.at("//para[@id='para6']")) # Type B error
    log.add("ERR10", xml.at("//para[@id='para6']")) # Type C error -
    # not suppressed

    # Messages without node location (string locations - should not be filtered)
    log.add("ERR11", "Manual location 1")
    log.add("ERR12", "Manual location 2")

    # Messages with nil location (should not be filtered)
    log.add("ERR13", nil)

    # Additional messages in various sections for more comprehensive test
    log.add("ERR14", xml.at("//title[@id='title1']")) # In intro - suppressed
    log.add("ERR15", xml.at("//para[@id='para3']")) # In sub1-p5 range -
    # suppressed
    log.add("ERR16", xml.at("//section[@id='sec2']")) # main section
    # but not in sub1-p5 - not suppressed
    log.add("ERR17", xml.at("//para[@id='para6']"))  # In conclusion
    log.add("ERR18", xml.at("//para[@id='para6']"))  # In conclusion
    log.add("ERR19", xml.at("//para[@id='para1']"))  # In intro - suppressed
    log.add("ERR20", xml.at("//para[@id='para4']"))  # In sub1-p5 range -
    # suppressed

    # Messages outside all suppressed ranges
    log.add("ERR21", "Outside location")
    log.add("ERR22", nil)

    # Set up location-based suppression
    log.suppress_log = {
      severity: 4,
      category: [],
      error_ids: [],
      locations: [
        { from: "intro" }, # Suppress all messages in intro section
        { from: "sub1", to: "p5" }, # Suppress all messages from sub1 to p5
        { from: "conclusion", error_ids: ["ERR08", "ERR09"] },
        # Suppress only ERR08 and ERR09 in conclusion
      ],
    }

    # Count messages before filtering
    expect(log.messages.length).to eq 22

    # No location filtering without the error ranges: the report keeps all
    expect(reported(log).length).to eq 22

    # With the error ranges, the report applies the location filter.
    # Expected to remain:
    # - ERR11, ERR12 (string locations)
    # - ERR13 (nil location)
    # - ERR10, ERR17, ERR18 (in conclusion but not in error_ids list)
    # - ERR16 (in main section but before sub1)
    # - ERR21, ERR22 (outside locations)
    log.add_error_ranges(xml)
    kept = %w(ERR10 ERR11 ERR12 ERR13 ERR16 ERR17 ERR18 ERR21 ERR22)
    expect(reported(log).map(&:first)).to match_array kept

    # The hash store is filtered by the same rule
    log.filter_locations
    remaining_error_ids = log.messages.map { |m| m[:error_id].to_s }
    expect(remaining_error_ids).to match_array kept
  end

  it "suppresses only messages matching error_regexes patterns" do
    messages = {
      "FLAVOR_60": { error: "%s", severity: 2, category: "Style" },
    }
    log = Metanorma::Utils::Log.new(messages)
    log.suppress_log[:error_regexes] = [/decimal point/, /SI unit/]

    log.add("FLAVOR_60", nil, params: ["possible decimal point: 2.0"])
    log.add("FLAVOR_60", nil,
            params: ["no space between number and SI unit: 2u"])
    log.add("FLAVOR_60", nil, params: ["unrelated style warning"])

    expect(log.messages.map { |e| e[:error] })
      .to eq ["unrelated style warning"]
  end

  it "logs all messages when error_regexes is empty" do
    messages = {
      "FLAVOR_60": { error: "%s", severity: 2, category: "Style" },
    }
    log = Metanorma::Utils::Log.new(messages)

    log.add("FLAVOR_60", nil, params: ["possible decimal point: 2.0"])

    expect(log.messages.map { |e| e[:error] })
      .to eq ["possible decimal point: 2.0"]
  end

  describe "declarative suppression hook" do
    # Real stub for the suppression object contract: answers action_for
    # with a canned result for selected ids.
    class SuppressionStub
      def initialize(actions)
        @actions = actions
      end

      def action_for(id:, **)
        @actions[id.to_s]
      end
    end

    let(:messages) do
      {
        "FLAVOR_3": { error: "Fatal one", severity: 0, category: "Cat A" },
        "FLAVOR_5": { error: "Style one", severity: 2, category: "Cat B" },
        "FLAVOR_7": { error: "Other one", severity: 1, category: "Cat B" },
      }
    end

    it ":off drops the entry from the active log and records it" do
      log = Metanorma::Utils::Log.new(messages)
      log.suppression = SuppressionStub.new(
        "FLAVOR_5" => { action: :off, reason: "house style waived" },
      )
      log.add("FLAVOR_5", nil)
      log.add("FLAVOR_7", nil)

      expect(log.messages.map { |e| e[:error_id] }).to eq ["FLAVOR_7"]
      expect(log.suppressed?).to be true
      expect(log.suppressed_messages).to eq [
        { error_id: "FLAVOR_5", location: "", severity: 2,
          error: "Style one", context: "", line: "000000", anchor: nil,
          id: nil, suppressed_by: "house style waived",
          original_severity: 2 },
      ]
    end

    it "a severity-0 entry suppressed by :off never aborts" do
      log = Metanorma::Utils::Log.new(messages)
      log.suppression = SuppressionStub.new(
        "FLAVOR_3" => { action: :off, reason: "not applicable here" },
      )
      log.add("FLAVOR_3", nil)

      expect(log.abort_messages).to eq []
      expect(log.messages).to eq []
      expect(log.suppressed_messages.map { |e| e[:error_id] })
        .to eq ["FLAVOR_3"]
    end

    it ":reclassify downgrades a severity-0 entry so it does not abort" do
      log = Metanorma::Utils::Log.new(messages)
      log.suppression = SuppressionStub.new(
        "FLAVOR_3" => { action: :reclassify, reason: "downgraded",
                        severity: 3 },
      )
      expect { log.add("FLAVOR_3", nil) }
        .to output("Cat A: Fatal one\n").to_stderr

      expect(log.abort_messages).to eq []
      expect(log.messages).to eq [
        { error_id: "FLAVOR_3", location: "", severity: 3,
          error: "Fatal one", context: "", line: "000000", anchor: nil,
          id: nil },
      ]
    end

    it ":exclude drops the entry recording the matched reason" do
      log = Metanorma::Utils::Log.new(messages)
      log.suppression = SuppressionStub.new(
        "FLAVOR_7" => { action: :exclude, reason: "pattern matched" },
      )
      log.add("FLAVOR_7", nil)
      log.add("FLAVOR_5", nil)

      expect(log.messages.map { |e| e[:error_id] }).to eq ["FLAVOR_5"]
      expect(log.suppressed_messages).to eq [
        { error_id: "FLAVOR_7", location: "", severity: 1,
          error: "Other one", context: "", line: "000000", anchor: nil,
          id: nil, suppressed_by: "pattern matched", original_severity: 1 },
      ]
    end

    it ":allow routes the entry to the suppressed store, audited" do
      log = Metanorma::Utils::Log.new(messages)
      log.suppression = SuppressionStub.new(
        "FLAVOR_5" => { action: :allow, reason: "allowed by config: a PDF" },
      )
      log.add("FLAVOR_5", nil)
      log.add("FLAVOR_7", nil)

      expect(log.messages.map { |e| e[:error_id] }).to eq ["FLAVOR_7"]
      expect(log.suppressed_messages).to eq [
        { error_id: "FLAVOR_5", location: "", severity: 2,
          error: "Style one", context: "", line: "000000", anchor: nil,
          id: nil, suppressed_by: "allowed by config: a PDF",
          original_severity: 2 },
      ]
    end

    it "without suppression, behavior is unchanged" do
      log = Metanorma::Utils::Log.new(messages)
      log.add("FLAVOR_3", nil)
      log.add("FLAVOR_5", nil)

      expect(log.suppression).to be_nil
      expect(log.suppressed?).to be false
      expect(log.suppressed_messages).to eq []
      expect(log.abort_messages).to eq ["Fatal one"]
      expect(log.messages.map { |e| e[:error_id] })
        .to eq %w(FLAVOR_3 FLAVOR_5)
    end

    it "nil and non-hash action_for results leave entries untouched" do
      log = Metanorma::Utils::Log.new(messages)
      log.suppression = SuppressionStub.new("FLAVOR_5" => nil)
      log.add("FLAVOR_5", nil)

      expect(log.messages.map { |e| e[:error_id] }).to eq ["FLAVOR_5"]
      expect(log.suppressed_messages).to eq []
    end
  end
end
