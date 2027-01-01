require "spec_helper"
require "fileutils"

RSpec.describe Metanorma::Standoc, type: :validation do
  # A STANDOC_7 entry in diagnostics_text: raised as STANDOC_7, or an
  # rng:* schema finding whose message_ref is STANDOC_7.
  let(:standoc7_entry) { /^(?:STANDOC_7|\S+ \(STANDOC_7\)) / }

  it "generates the diagnostics report, and no error file" do
    FileUtils.rm_f %w(spec/assets/xref_error.err.html
                      spec/assets/xref_error.diagnostics.json)
    # checks the report files, not the build gate: the broken xref
    # (STANDOC_38, STANDOC_75) is reclassified to warning
    Asciidoctor.convert_file "spec/assets/xref_error.adoc",
                             { attributes: {
                               "backend" => "standoc",
                               "validation-warning" => "STANDOC_38, STANDOC_75",
                             }, safe: 0,
                               header_footer: true,
                               requires: ["metanorma-standoc"],
                               failure_level: 4, mkdirs: true, to_file: nil }
    expect(File.exist?("spec/assets/xref_error.diagnostics.json")).to be true
    expect(File.exist?("spec/assets/xref_error.err.html")).to be false
  end

  it "aborts on a missing include file" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      include::spec/subdir/a4.adoc[]

    INPUT
    result = convert_and_expect_abort(input, [OPTIONS[0].merge(safe: :unsafe)])
    expect(result[:errors])
      .to include("Unresolved directive in &lt;stdin&gt; - include::spec/subdir/a4.adoc[]")
  end

  it "does not raise on an unresolved include with a non-standoc converter" do
    exts = proc do
      preprocessor Metanorma::Standoc::ResolveIncludePreprocessor
    end
    expect do
      Asciidoctor.convert("include::spec/subdir/missing.adoc[]",
                          backend: "html5", safe: :unsafe, extensions: exts)
    end.not_to raise_error
  end

  it "names the include jail and --base-dir when the target exists outside it" do
    docfile = File.expand_path("test.adoc")
    outside = File.expand_path("../standoc-69-outside-target.adoc")
    File.write(outside, "== Outside content\n")
    input = <<~INPUT
      = Document title
      Author
      :docfile: #{docfile}
      :nodoc:

      include::../standoc-69-outside-target.adoc[]

    INPUT
    result = convert_and_expect_abort(
      input, [OPTIONS[0].merge(safe: :safe, base_dir: File.dirname(docfile))]
    )
    expect(result[:errors]).to include("STANDOC_69")
    expect(result[:errors]).to include("include jail")
    expect(result[:errors]).to include("--base-dir")
  ensure
    FileUtils.rm_f(outside)
    FileUtils.rm_f(%w[test.adoc test.diagnostics.json test.xml])
  end

  it "aborts on a missing boilerplate file" do
    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :boilerplate-authority: spec/subdir/a4.adoc

    INPUT
    begin
      expect do
        a = [OPTIONS[0].merge(safe: :unsafe)]
        Asciidoctor.convert(input, *a)
      end.to raise_error(SystemExit)
    rescue SystemExit, RuntimeError
    end
    expect(diagnostics_text)
      .to include("Specified boilerplate file does not exist: ./spec/subdir/a4.adoc")

    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :boilerplate-authority:#{' '}

    INPUT
    begin
      expect do
        a = [OPTIONS[0].merge(safe: :unsafe)]
        Asciidoctor.convert(input, *a)
      end.not_to raise_error(SystemExit)
    rescue SystemExit, RuntimeError
    end
  end

  it "aborts on embedding a headerless document" do
    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      embed::spec/assets/subdir/a4.adoc[]

    INPUT

    expect { Asciidoctor.convert(input, *OPTIONS) }.to abort_with_message(
      "Embedding an incomplete document with no header:",
    )
  end

  it "aborts on attaching a non-existent file" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      [bibliography]
      == Bibliography
      * [[[ievterms,attachment:(./hien/spec_helper.rb)]]]

    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .to include(%(Attachment hien/spec_helper.rb does not exist))
  end

  it "aborts on an index cross-reference with too few terms" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Clause 1
      index:see[term]

    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .to include("invalid index \"see\" cross-reference: wrong number of attributes in `index:see[term]`")
    expect(result[:xml_exists]).to be false
  end

  it "aborts on an index cross-reference with too many terms" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Clause 1
      index:see[term,a,b,c,d,e]

    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .to include("invalid index \"see\" cross-reference: wrong number of attributes in `index:see[term,a,b,c,d,e]`")
    expect(result[:xml_exists]).to be false
  end

  it "aborts on passing through invalid Metanorma XML with no format specification" do
    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"

    # Test case 1: Invalid formula with fred element
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Clause

      ++++
      <formula>
      <fred/>
      <stem>
      <asciimath/>
      </stem>
      </formula>
      ++++
    INPUT
    expect { Asciidoctor.convert(input, *OPTIONS) }.to abort_with_message(
      "Invalid passthrough content",
    )

    # Test case 2: Invalid formulae element
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Clause

      ++++
      <formulae>
      <fred/>
      <stem>
      <asciimath/>
      </stem>
      </formulae>
      ++++
    INPUT
    expect { Asciidoctor.convert(input, *OPTIONS) }.to abort_with_message(
      "Invalid passthrough content",
    )

    # Test case 3: Valid formula without fred element - should not raise error
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Clause

      ++++
      <formula>
      <stem>
      <asciimath/>
      </stem>
      </formula>
      ++++
    INPUT
    expect { Asciidoctor.convert(input, *OPTIONS) }.not_to abort_with_message(
      "Invalid passthrough content",
    )

    # Test case 4: Invalid formula with format=html - should not raise error
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Clause

      [format=html]
      ++++
      <formula>
      <fred/>
      <stem>
      <asciimath/>
      </stem>
      </formula>
      ++++
    INPUT
    expect { Asciidoctor.convert(input, *OPTIONS) }.not_to abort_with_message(
      "Invalid passthrough content",
    )

    # Test case 5: Malformed XML - should not raise specific error
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Clause

      ++++
      <formula>
      <stem>
      <fred/>
      ++++
    INPUT
    expect { Asciidoctor.convert(input, *OPTIONS) }.not_to abort_with_message(
      "Invalid passthrough content",
    )
  end

  it "aborts on embedding a missing document" do
    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      embed::spec/assets/a6.adoc[]

    INPUT
    #     begin
    #       expect do
    #         Asciidoctor.convert(input, *OPTIONS)
    #       end.to raise_error(RuntimeError)
    #     rescue SystemExit, RuntimeError
    #     end
    #     begin
    #       expect do
    #         Asciidoctor.convert(input, *OPTIONS)
    #       end.to output("Missing embed file: spec/assets/a5.").to_stderr
    #     rescue SystemExit, RuntimeError
    #     end
    expect { Asciidoctor.convert(input, *OPTIONS) }.to abort_with_message(
      "Missing embed file:",
    )
  end

  it "aborts on empty table" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      .Malformed table
      |===

      |===

    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors]).to include("Empty table")
    expect(result[:xml_exists]).to be false

    # metanorma-extension section allows empty tables without aborting
    input2 = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == metanorma-extension
      .Malformed table
      |===

      |===

    INPUT
    errors = convert_and_capture_errors(input2)
    expect(errors).not_to include("Empty table")
  end

  it "aborts on malformed URI" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      http://a@x@x@[x]

    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors]).to include("Malformed URI: http://a@x@x@")
    expect(result[:xml_exists]).to be false

    # Valid internationalized domain should not abort
    input2 = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      http://www.詹姆斯.com/[x]

    INPUT
    errors = convert_and_capture_errors(input2)
    expect(errors).not_to include("Malformed URI: http:")
  end

  it "warns and aborts if malformed MathML" do
    mock_plurimath_error(2)

    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    begin
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :stem:

        [stem]
        ++++
        <math><mew>1<mn>3</mn>2</mn></math>
        ++++

        [stem]
        ++++
        sum x
        ++++
      INPUT
      expect do
        Asciidoctor.convert(input, *OPTIONS)
      end.to raise_error(SystemExit)
    rescue SystemExit, RuntimeError
    end
    #     expect(diagnostics_text)
    #       .to include("Invalid MathML")
    #     expect(diagnostics_text)
    #       .to include("<mew>1<mn>3</mn>2</mn>")
    #     expect(diagnostics_text)
    #       .to include("Asciimath original: sum x")
    #     expect(diagnostics_text)
    #       .to include("<mo>∑</mo>")
    expect(File.exist?("test.xml")).to be false
  end

  # Regression: plurimath pretty-prints to_mathml output, and under the full
  # metanorma stack its mathml parser rejected that inter-element whitespace
  # for compound expressions containing a script construct (msup/msub/
  # msubsup) — e.g. y^2 = x^3 + ax + b. math_validate round-trips the
  # generated MathML back through Plurimath::Math.parse, so valid display
  # math fatal-aborted the build (STANDOC_33, severity 0). Lone scripts, flat
  # expressions, fractions and roots were unaffected, which is why it went
  # unnoticed. The parse failure only reproduces under the larger loaded
  # dependency set (metanorma-cli / a flavour), not standoc's own spec
  # bundle, so we guard the fix directly: mathml_sanitise must strip the
  # pretty-print whitespace before validation.
  it "mathml_sanitise strips inter-element pretty-print whitespace" do
    node = Nokogiri::XML(<<~MML).root
      <math xmlns="http://www.w3.org/1998/Math/MathML" displaystyle="true">
        <msup>
          <mi>y</mi>
          <mn>2</mn>
        </msup>
        <mo>=</mo>
        <mi>x</mi>
      </math>
    MML
    out = Metanorma::Standoc::Validate.allocate.send(:mathml_sanitise, node)
    expect(out).not_to match(/>\s*\n\s*</)
    expect(out).to include("<msup><mi>y</mi><mn>2</mn></msup>")
  end

  # Regression (standoc#1495): the validator's namespace-prefix strip
  # matched into attribute values, and a MathML 4 intent marker's colon —
  # plurimath writes `standard-uncertainty:concise(1.230,0.004)` on the
  # mrow carrying the GUM concise reporting form — corrupted the marker
  # into an element name, fatal-aborting every build of the GUM's own
  # §7.2.2 form 2 (STANDOC_33).
  it "keeps an intent marker whose value carries a colon" do
    FileUtils.rm_f "test.xml"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :stem:

      The result stem:["ustd(1.230(4))"] is reported.
    INPUT
    expect { Asciidoctor.convert(input, *OPTIONS) }.not_to raise_error
    expect(File.read("test.xml"))
      .to include('intent="standard-uncertainty:concise(1.230,0.004)"')
  end

  it "keeps a colon-bearing intent marker through prefixed MathML passthrough" do
    FileUtils.rm_f "test.xml"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :stem:

      [stem]
      ++++
      <mml:math xmlns:mml="http://www.w3.org/1998/Math/MathML"><mml:mrow intent="standard-uncertainty:concise(1.230,0.004)"><mml:mn>1.230</mml:mn><mml:mrow><mml:mo>(</mml:mo><mml:mn>4</mml:mn><mml:mo>)</mml:mo></mml:mrow></mml:mrow></mml:math>
      ++++
    INPUT
    expect { Asciidoctor.convert(input, *OPTIONS) }.not_to raise_error
    xml = File.read("test.xml")
    expect(xml).to include('intent="standard-uncertainty:concise(1.230,0.004)"')
    expect(xml).not_to include("mml:")
  end

  #   it "warns about malformed LaTeX" do
  #   FileUtils.rm_f "test.diagnostics.json"
  #   Asciidoctor.convert(<<~"INPUT", *OPTIONS)
  #   #{VALIDATING_BLANK_HDR}
  #
  #   == Clause 1
  #
  #   latexmath:[\\[ \\text{Odd integer = 51, \\quad \\text{Even integers } = 50 \\]]
  #
  #   === Clause 1.1
  #
  #   Subclause
  #   INPUT
  #   expect(diagnostics_text).to include("latexmlmath failed to process equation")
  #   end

  #   it "warns about reparsing LaTeX" do
  #     FileUtils.rm_f "test.diagnostics.json"
  #     expect { Asciidoctor.convert(<<~"INPUT", *OPTIONS) }.to output(/Retrying/).to_stderr
  #   #{VALIDATING_BLANK_HDR}
  #
  #   == Clause 1
  #
  #   [latexmath]
  #   ++++
  #   \\pmatrix{ \\hat{e}_{\\xi} \\cr \\hat{e}_{\\eta}
  #   \\cr \\hat{e}_{\\zeta} } = {\\bf T} \\pmatrix{ \\hat{e}_x \\cr \\hat{e}_y \\cr  \\hat{e}_z },
  #   ++++
  #
  #   === Clause 1.1
  #
  #   Subclause
  #   INPUT
  #   end

  it "warns about hanging paragraphs" do
    errors = convert_and_capture_errors(<<~"INPUT")
      #{VALIDATING_BLANK_HDR}

      == Clause 1

      Paragraph

      === Clause 1.1

      Subclause
    INPUT
    expect(errors).to include("Hanging paragraph in clause")
  end

  it "warns that video is a skipped node" do
    errors = convert_and_capture_errors(<<~"INPUT")
      #{validating_hdr_warning('STANDOC_29')}

      video::video_file.mp4[]
    INPUT
    expect(errors).to include("converter missing for video node")
  end

  it "warns that figure does not have title" do
    errors = convert_and_capture_errors(<<~"INPUT")
      #{VALIDATING_BLANK_HDR}

      image::spec/examples/rice_images/rice_image1.png[]
    INPUT
    expect(errors).to include("Figure should have title")
  end

  it "aborts if callouts do not match annotations" do
    # Scenario 1: 1 callout in code, 2 annotations - should abort
    input = <<~INPUT
      #{VALIDATING_BLANK_HDR}
      [source,ruby]
      --
      puts "Hello, world." <1>
      %w{a b c}.each do |x|
        puts x
      end
      --
      <1> This is one callout
      <2> This is another callout
    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .to include("mismatch of callouts (1) and annotations (2)")
    expect(result[:xml_exists]).to be false

    # Scenario 2: 2 callouts in code, 1 annotation - should abort
    input2 = <<~INPUT
      #{VALIDATING_BLANK_HDR}
      [source,ruby]
      --
      puts "Hello, world." <1>
      %w{a b c}.each do |x|
        puts x
      end <2>
      --
      <1> This is one callout
    INPUT
    result2 = convert_and_expect_abort(input2)
    expect(result2[:errors])
      .to include("mismatch of callouts (2) and annotations (1)")
    expect(result2[:xml_exists]).to be false

    # Scenario 3: Mismatched annotation numbers (<1> and <3>) - should not abort
    input3 = <<~INPUT
      #{VALIDATING_BLANK_HDR}
      [source,ruby]
      --
      puts "Hello, world." <1>
      %w{a b c}.each do |x|
        puts x
      end <2>
      --
      <1> This is one callout
      <3> This is another callout
    INPUT
    errors3 = convert_and_capture_errors(input3)
    expect(errors3).not_to include("mismatch of callouts")

    # Scenario 4: Matching callouts and annotations - should not abort
    input4 = <<~INPUT
      #{VALIDATING_BLANK_HDR}
      [source,ruby]
      --
      puts "Hello, world." <1>
      %w{a b c}.each do |x|
        puts x
      end <2>
      --
      <1> This is one callout
      <2> This is another callout
    INPUT
    errors4 = convert_and_capture_errors(input4)
    expect(errors4).not_to include("mismatch of callouts")

    # Scenario 5: Callouts without annotations block - should warn but not abort
    input5 = <<~INPUT
      #{validating_hdr_warning('STANDOC_62')}
      [source,ruby]
      --
      puts "Hello, world." <1>
      %w{a b c}.each do |x|
        puts x
      end <2>
    INPUT
    errors5 = convert_and_capture_errors(input5)
    expect(errors5).not_to include("mismatch of callouts")
    expect(errors5)
      .to include("Sourcecode with callout markup but no annotations")
  end

  it "warns that Table should have title" do
    errors = convert_and_capture_errors(<<~"INPUT")
      #{VALIDATING_BLANK_HDR}

      |===
      |a |b |c
      |===
    INPUT
    expect(errors).to include("Table should have title")

    errors = convert_and_capture_errors(<<~"INPUT")
      #{VALIDATING_BLANK_HDR}

      == metanorma-extension

      |===
      |a |b |c
      |===
    INPUT
    expect(errors).not_to include("Table should have title")
  end

  context "with untitled clauses" do
    let(:header) do
      <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :docnumber: 1000
        :copyright-year: 2026
        :publisher: Ribose
        :no-isobib:
      INPUT
    end

    let(:marked) { "#{header}\n[%untitled]\n== Discarded heading\n\nPara\n" }
    let(:unmarked) { "#{header}\n== {blank}\n\nPara\n" }
    let(:marked_annex) do
      <<~INPUT
        #{header}
        == Main clause

        Para

        [appendix%untitled]
        == Discarded heading

        Para
      INPUT
    end

    it "accepts an unmarked titleless clause in the schema" do
      expect { Asciidoctor.convert(unmarked, *OPTIONS) }
        .to output(/Syntax Valid!/).to_stderr
    end

    it "warns about an unmarked titleless clause" do
      expect(convert_and_capture_errors(unmarked))
        .to include("Clause should have title")
    end

    it "writes the marker and drops the heading" do
      xml = Asciidoctor.convert(marked, *OPTIONS)
      doc = Nokogiri::XML(xml).remove_namespaces!
      clause = doc.at_xpath("//sections/clause[@untitled='true'][not(title)]")
      expect(clause).not_to be_nil
    end

    it "does not warn about an intentionally untitled clause" do
      expect(convert_and_capture_errors(marked))
        .not_to include("Clause should have title")
    end

    it "does not warn about a titled clause" do
      expect(convert_and_capture_errors(unmarked.sub("{blank}", "Title")))
        .not_to include("Clause should have title")
    end

    it "accepts a marked titleless clause in the schema" do
      expect { Asciidoctor.convert(marked, *OPTIONS) }
        .to output(/Syntax Valid!/).to_stderr
    end

    it "accepts a marked titleless subclause after a parent paragraph" do
      input = <<~INPUT
        #{header}
        == Main

        Para

        [%untitled]
        === Discarded

        Para
      INPUT
      xml = nil
      expect { xml = Asciidoctor.convert(input, *OPTIONS) }
        .to output(/Syntax Valid!/).to_stderr
      doc = Nokogiri::XML(xml).remove_namespaces!
      path = "//sections/clause[p]/clause[@untitled='true'][not(title)]"
      expect(doc.at_xpath(path)).not_to be_nil
    end

    it "accepts a marked titleless annex in the schema" do
      xml = nil
      expect { xml = Asciidoctor.convert(marked_annex, *OPTIONS) }
        .to output(/Syntax Valid!/).to_stderr
      doc = Nokogiri::XML(xml).remove_namespaces!
      expect(doc.at_xpath("//annex[@untitled='true'][not(title)]"))
        .not_to be_nil
    end
  end

  it "validates document against ISO XML schema" do
    errors = convert_and_capture_errors(<<~"INPUT")
      #{VALIDATING_BLANK_HDR}

      [align=mid-air]
      Para
    INPUT
    # leptris (unlike Jing) drops the attribute diagnostic when the element
    # is also position-invalid: https://github.com/leptris/leptris/issues/1704
    expect(errors).to include('element "p" not allowed')
  end

  context "logging errors" do
    # These examples check the log's content and filters, not the build
    # gate: the broken xref (STANDOC_38, STANDOC_75) is reclassified to
    # warning.
    let(:input) do
      <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :no-pdf:
        :validation-warning: STANDOC_38, STANDOC_75
        :no-isobib-cache:

        [[Clause1]]
        == Clause
        [align=mid-air]
        A <<X>>

        [bibliography]
        == Normative References
        * [[[iev,ISO 0a]]], _iev_

      INPUT
    end

    it "provides context for log" do
      FileUtils.rm_f "test.xml"
      FileUtils.rm_f "test.diagnostics.json"
      begin
        input1 = <<~INPUT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :no-pdf:

          [[abc]]
          == Clause 1

          [[abc]]
          == Clause 2
        INPUT
        expect do
          Asciidoctor.convert(input1, *OPTIONS)
        end.to raise_error(SystemExit)
      rescue SystemExit, RuntimeError
      end
      f = diagnostics_text
      expect(f)
        .to include("ID abc has already been used at line")
      expect(f)
        .to include(%(anchor="abc"))
    end

    it "logs Relaton and Metanorma errors onto Metanorma log" do
      errors = convert_and_capture_errors(input)
      expect(errors).to include("`ISO 0a`")
      # relaton >= db9840bdf parses identifiers with a different engine;
      # malformed ISO 0a surfaces as a parser expectation listing the
      # identifier kinds, not the old RELATON_3 code line
      expect(errors).to include("expected one of")
      expect(errors).to include("STANDOC_38")
      expect(errors).to include("Crossreference target X is undefined")
      expect(errors).to match(standoc7_entry)
      expect(errors).to include("value of attribute \"align\" is invalid")
    end

    it "filters errors in Metanorma log" do
      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  ":log-filter-severity: 2\n:no-isobib-cache:"),
      )
      # relaton >= 3.0.x logs the malformed-identifier line at INFO
      # (relaton-db INFO: "Failed to match ..."), so the severity-2
      # filter now drops it — and with it the parse-expectation
      # listing that accompanied it. Standoc's own severities are
      # unchanged. (Was: kept visible, per the db9840bdf
      # classification this example has tracked through two drifts.)
      expect(errors).not_to include("`ISO 0a`")
      expect(errors).not_to include("expected one of")
      expect(errors).to include("STANDOC_38")
      expect(errors).to include("Crossreference target X is undefined")
      expect(errors).not_to match(standoc7_entry)
      expect(errors).not_to include("value of attribute \"align\" is invalid")

      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  ":log-filter-category: Relaton, Anchors \n " \
                  ":no-isobib-cache:"),
      )
      expect(errors).not_to include("`ISO 0a`")
      expect(errors).not_to include("expected one of")
      expect(errors).not_to include("STANDOC_38")
      expect(errors).not_to include("Crossreference target X is undefined")
      expect(errors).to match(standoc7_entry)
      expect(errors).to include("value of attribute \"align\" is invalid")

      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  ":log-filter-category: Metanorma XML Syntax \n" \
                  ":no-isobib-cache:"),
      )
      expect(errors).to include("`ISO 0a`")
      expect(errors).to include("expected one of")
      expect(errors).to include("STANDOC_38")
      expect(errors).to include("Crossreference target X is undefined")
      expect(errors).not_to match(standoc7_entry)
      expect(errors).not_to include("value of attribute \"align\" is invalid")

      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  ":log-filter-error-ids: STANDOC_38, RELATON_3\n" \
                  ":no-isobib-cache:"),
      )
      # RELATON_3 no longer exists as a filterable id on relaton >=
      # db9840bdf, so the malformed-identifier line survives the filter
      expect(errors).to include("`ISO 0a`")
      expect(errors).not_to include("STANDOC_38")
      expect(errors).not_to include("Crossreference target X is undefined")
      expect(errors).to match(standoc7_entry)
      expect(errors).to include("value of attribute \"align\" is invalid")
    end

    it "filters errors by message regex in Metanorma log" do
      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  ":log-filter-error-regex: Crossreference target," \
                  "value of attribute\n" \
                  ":no-isobib-cache:"),
      )
      expect(errors).not_to include("Crossreference target X is undefined")
      expect(errors).not_to include("value of attribute \"align\" is invalid")
      # other messages under the same codes survive the text filter
      expect(errors).to match(standoc7_entry)
    end

    it "filters errors by location in Metanorma log" do
      l = ":log-filter-error-loc: "
      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  l + '{ "from": "Clause3" }'),
      )
      expect(errors).to include("STANDOC_38")

      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  l + '{ "from": "Clause1" }'),
      )
      expect(errors).not_to include("STANDOC_38")

      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  l + '{ "from": "Clause1", "error_ids": ["STANDOC_39"] }'),
      )
      expect(errors).to include("STANDOC_38")

      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  l + '{ "from": "Clause1", "error_ids": ["STANDOC_39", "STANDOC_38"] }'),
      )
      expect(errors).not_to include ("STANDOC_38")

      errors = convert_and_capture_errors(
        input.sub(":no-isobib-cache:",
                  l + '[{ "from": "Clause1", "error_ids": ["STANDOC_39", "STANDOC_38"] }, { "from": "Clause3" }]'),
      )
      expect(errors).not_to include ("STANDOC_38")
    end

    it "filters errors by location in Metanorma log using annotations" do
      annotation = <<~ANNOTATION

        [from="Clause3",type="ignore-log"]
        ****
        ERRORS
        ****
      ANNOTATION

      # Wrong type - annotation not recognized
      xml = Asciidoctor.convert(
        input + annotation.sub("ignore-log", "ignore-me"), *OPTIONS
      )
      expect(xml).to include("</annotation>")

      # Clause3 with no errors specified - should include STANDOC_38
      xml = Asciidoctor.convert(
        input + annotation.sub("ERRORS", ""), *OPTIONS
      )
      expect(xml).not_to include("</annotation>")
      errors = convert_and_capture_errors(input + annotation.sub("ERRORS", ""))
      expect(errors).to include("STANDOC_38")

      # Clause1 with no errors specified - should filter STANDOC_38
      errors = convert_and_capture_errors(
        input + annotation.sub("Clause3", "Clause1").sub("ERRORS", ""),
      )
      expect(errors).not_to include("STANDOC_38")

      # Clause1 with STANDOC_39 only - should not filter STANDOC_38
      errors = convert_and_capture_errors(
        input + annotation.sub("Clause3", "Clause1").sub("ERRORS",
                                                         "STANDOC_39"),
      )
      expect(errors).to include("STANDOC_38")

      # Clause1 with both STANDOC_39 and STANDOC_38 - should filter STANDOC_38
      errors = convert_and_capture_errors(
        input + annotation.sub("Clause3", "Clause1")
        .sub("ERRORS", "STANDOC_39, STANDOC_38"),
      )
      expect(errors).not_to include ("STANDOC_38")

      # Multiple annotations - should filter STANDOC_38
      errors = convert_and_capture_errors(
        input + annotation.sub("Clause3", "Clause1")
        .sub("ERRORS", "STANDOC_39, STANDOC_38") +
        annotation.sub("Clause3", "Clause1").sub("ERRORS", ""),
      )
      expect(errors).not_to include ("STANDOC_38")
    end
  end

  it "warns and aborts if concept attributes are malformed" do
    FileUtils.rm_f  "test.xml"
    FileUtils.rm_f  "test.diagnostics.json"
    begin
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:

        == Symbols and Abbreviated Terms
        [[def]]DEF:: def

        {{<<def>>,term,option="noital"}}
      INPUT
      expect do
        Asciidoctor.convert(input, *OPTIONS)
      end.to raise_error (RuntimeError)
    rescue SystemExit, RuntimeError
    end
    expect(diagnostics_text)
      .to include ('processing {{&lt;&lt;def&gt;&gt;,term,option="noital"}}: error processing ,term,option="noital" as CSV')
    expect(File.exist?("test.xml")).to be false
  end

  it "warns and aborts if concept/xref does not point to term or definition" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      [[abc]]
      == Clause 1
      [[ghi]]A:: B

      == Terms and Definitions

      [[jkl]]
      === Term1

      ==== Term2

      == Symbols and Abbreviated Terms
      [[def]]DEF:: def

      {{<<jkl>>,term1}}
      {{<<abc>>,term}}
      {{<<def>>,term}}
      {{<<ghi>>,term}}
      {{Terms and Definitions}}
    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .to include(%(Term reference to `Terms-and-Definitions` missing: "Terms-and-Definitions" is not defined in document))
    expect(result[:errors])
      .to include ("Concept term1 is pointing to jkl, which is not a term or symbol. Did you mean to point to a subterm?")
    expect(result[:errors])
      .to include ("Concept term is pointing to abc, which is not a term or symbol")
    expect(result[:errors])
      .not_to include ("Concept term is pointing to def, which is not a term or symbol")
    expect(result[:errors])
      .to include ("Concept term is pointing to ghi, which is not a term or symbol")
    expect(result[:xml_exists]).to be false
  end

  it "warns and aborts if related/xref does not point to term or definition" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      [[abc]]
      == Clause 1
      [[ghi]]A:: B

      == Symbols and Abbreviated Terms
      [[def]]DEF:: def

      related:see[<<abc>>,term]
      related:see[<<def>>,term]
      related:see[<<ghi>>,term]
    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .to include ("Related term is pointing to abc, which is not a term or symbol")
    expect(result[:errors])
      .not_to include ("Related term is pointing to def, which is not a term or symbol")
    expect(result[:errors])
      .to include ("Related term is pointing to ghi, which is not a term or symbol")
    expect(result[:xml_exists]).to be false
  end

  it "warns and aborts if a designation appears in a non-term clause" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      [[abc]]
      == Clause 1

      preferred:[ABC]

      alt:[DE&F]

      == Clause 2

      [[ghi]]
      === Clause 3

      deprecated:[GHI]
    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .to include ("Clause not recognised as a term clause, but contains designation markup")
    expect(result[:errors])
      .to include ("ABC, DE&amp;F")
    expect(result[:errors])
      .to include ("GHI")
    expect(result[:xml_exists]).to be false
  end

  it "warns and aborts if id used twice" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      [[abc]]
      == Clause 1

      [[abc]]
      == Clause 2
    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .to include("ID abc has already been used at line")
    expect(result[:xml_exists]).to be false
  end

  it "does not warn and abort if columns and rows not out of bounds" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Clause

      [cols="1,1,1,1"]
      |===
      3.2+| a | a
      | a
      | a | a | a | a
      |===#{' '}
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors)
      .not_to include ("Table exceeds maximum number of columns defined")
    expect(errors)
      .not_to include ("Table rows in table are inconsistent: check rowspan")
    expect(errors)
      .not_to include ("Table rows in table cannot go outside thead: check rowspan")
  end

  it "warns if rowspan goes across thead" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Clause

      [cols="1,1,1,1",headerrows=2]
      |===
      3.3+| a | a

      | a
      | a | a | a | a
      |===
    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .to include ("Table rows in table cannot go outside thead: check rowspan")

    # metanorma-extension section allows the same construct without error
    input2 = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == metanorma-extension

      [cols="1,1,1,1",headerrows=2]
      |===
      3.3+| a | a

      | a
      | a | a | a | a
      |===#{' '}
    INPUT
    errors = convert_and_capture_errors(input2)
    expect(errors).not_to include("Table rows in table cannot go outside thead")
  end

  it "warns and aborts if rows out of bounds" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      |===
      .4+| a | a | a | a

      | a | a | a
      | a | a | a
      |===#{' '}
    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors])
      .not_to include ("Table exceeds maximum number of columns defined")
    expect(result[:errors])
      .to include("Table rows in table are inconsistent: check rowspan")
  end

  it "err file succesfully created for docfile path" do
    FileUtils.rm_rf "test"
    FileUtils.mkdir_p "test"
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      = Document title
      Author
      :docfile: test#{File::ALT_SEPARATOR || File::SEPARATOR}test.adoc
      :nodoc:

      == Clause 1

      Paragraph

      === Clause 1.1

      Subclause
    INPUT

    expect(File.read("test/test.diagnostics.json"))
      .to include("Hanging paragraph in clause")
  end

  it "Warning if no block for footnoteblock" do
    # message text only, not the build gate
    errors = convert_and_capture_errors(<<~INPUT)
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:
      :validation-warning: STANDOC_15

      footnoteblock:[id1]
    INPUT
    expect(errors).to include("Could not resolve footnoteblock:[id1]")
  end

  it "aborts if illegal connective is used between cross-references" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      [[id1]]
      == Clause

      A

      [[id2]]
      == Clause

      <<id1;through!id2>>

    INPUT
    result = convert_and_expect_abort(input, [OPTIONS[0].merge(safe: :unsafe)])
    expect(result[:errors])
      .to include("Illegal cross-reference connective: through")
  end

  it "Warning if xref/@target, xref/location/@target, index/@to does not point to a real anchor" do
    # message text only, not the build gate
    errors = convert_and_capture_errors(<<~INPUT)
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:
      :validation-warning: STANDOC_38, STANDOC_75

      <<id1>>
      <<id1;to!id2>>
      index-range:id3[(((A)))]
    INPUT
    expect(errors).to include("Crossreference target id1 is undefined")
    expect(errors).to include("Crossreference target id2 is undefined")
    expect(errors).to include("Crossreference target id3 is undefined")
  end

  it "Warns when an xref targets an unnumbered formula" do
    # message text only, not the build gate
    errors = convert_and_capture_errors(<<~INPUT)
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:
      :validation-warning: STANDOC_76

      <<eqn_TestUnnumbered>>

      [[eqn_TestUnnumbered]]
      [stem%unnumbered]
      ++++
      x = 1
      ++++
    INPUT
    expect(errors).to include("STANDOC_76")
    expect(errors).to include("unnumbered formula block")
  end

  it "Warns if illegal nesting of assets within assets" do
    errors = convert_and_capture_errors(<<~INPUT)
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      <<id2>>

      [[id2]]
      [NOTE]
      --
      |===
      |a |b

      |c a|[example]
      Example
      |===

      * A
      * B
      * C
      --
    INPUT
    expect(errors)
      .to include("There is an instance of table nested within note")
    expect(errors)
      .not_to include("There is an instance of example nested within table")
  end

  it "Warns if illegal nesting of assets within assets with crossreferencing" do
    errors = convert_and_capture_errors(<<~INPUT)
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      <<id2>>

      [NOTE]
      --
      [[id2]]
      |===
      |a |b

      |c |d
      |===

      * A
      * B
      * C
      --
    INPUT
    expect(errors)
      .to include("There is a crossreference to an instance of table " \
                  "nested within note")
  end

  it "Warns if illegal nesting of assets within assets with crossreferencing across a range" do
    errors = convert_and_capture_errors(<<~INPUT)
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      <<id1;to!id3>>

      [[id1]]
      [NOTE]
      --
      [[id2]]
      |===
      |a |b

      |c |d
      |===

      [[id3]]
      * A
      * B
      * C
      --
    INPUT
    expect(errors)
      .to include("There is a crossreference to an instance of table " \
                  "nested within note")
  end

  it "Warning if metadata deflist not after a designation" do
    errors = convert_and_capture_errors(<<~INPUT)
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      == Terms and definitions

      === Term 1

      Definition

      [%metadata]
      language:: fr
    INPUT
    expect(errors)
      .to include("Metadata definition list does not follow a term designation")
  end

  it "Warning if related term missing" do
    errors = convert_and_capture_errors(<<~"INPUT")
      #{validating_hdr_warning('STANDOC_27')}

      == Terms and definitions

      === Term 1

      related:see[xyz]

      Definition

    INPUT
    expect(errors)
      .to include("Error: Term reference to `xyz` missing:")
    expect(errors)
      .not_to include("Did you mean to point to a subterm?")

    errors = convert_and_capture_errors(<<~"INPUT")
      #{validating_hdr_warning('STANDOC_27')}

      [[xyz]]
      == Terms and definitions

      === Term 1

      related:see[xyz]

      Definition

    INPUT
    expect(errors)
      .to include("Error: Term reference to `xyz` missing:")
    expect(errors)
      .to include("Did you mean to point to a subterm?")

    errors = convert_and_capture_errors(<<~"INPUT")
      #{validating_hdr_warning('STANDOC_26')}

      == Terms and definitions

      === Term 1

      symbol:[xyz]

      Definition

    INPUT
    expect(errors)
      .to include("Symbol reference in `symbol[xyz]` missing:")

    errors = convert_and_capture_errors(<<~"INPUT")
      #{VALIDATING_BLANK_HDR}

      == Terms and definitions

      === Term 1

      related:see[xyz]
      symbol:[xyz1]

      Definition

      === xyz

      == Symbols and abbreviated terms

      xyz1:: B

    INPUT
    expect(errors)
      .not_to include("Error: Term reference to `xyz` missing:")
    expect(errors)
      .not_to include("Symbol reference in `symbol[xyz]` missing:")
  end

  it "warns if corrupt PNG" do
    FileUtils.rm_f "test.xml"

    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      == Clause
      image::spec/assets/corrupt.png[]

    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).to include("Corrupt PNG image")
    expect(File.exist?("test.xml")).to be true

    FileUtils.rm_f "test.xml"

    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      == Clause
      image::spec/assets/warning_test.png[]

    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).not_to include("Corrupt PNG image")
    expect(errors).to include("Warning on PNG image")
    expect(File.exist?("test.xml")).to be true
  end

  it "does not warn if not corrupt PNG" do
    FileUtils.rm_f "test.xml"

    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      == Clause
      image::spec/assets/correct.png[]

    INPUT

    errors = convert_and_capture_errors(input)
    expect(errors).not_to include("Corrupt PNG image")
    expect(File.exist?("test.xml")).to be true
  end

  it "warns when a fonts=embedded SVG has text but no embedded fonts" do
    font = "<style>@font-face { font-family: a; " \
           "src: url('data:#{svg_font_src}'); }</style>"
    text = "<text x='1' y='9'>a</text>"
    svg = lambda do |body|
      "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 9 9'>" \
        "#{body}</svg>"
    end
    File.write("nofont.svg", svg.call(text))
    # in order: has its font, the same in capitals, no text to render, no
    # font, font commented out, data that is not the font's src, a font
    # without data, an image as the font, a font rule quoted in another rule,
    # one shown as text and a six-byte WOFF2 prefix
    area = "<textArea x='1' y='9'>a</textArea>"
    capitals = font.sub("@font-face", "@FONT-FACE").sub("url", "URL")
    not_src = font.sub("src: url", "src: local(a); --icon: url")
    truncated = font.sub(svg_font_src, svg_font_src(svg_font_bytes[0, 6]))
    data = [font + text, capitals + text, "<path d='M0 0'/>", area,
            "<!-- #{font} -->#{text}", not_src + text,
            font.sub(svg_font_src, "") + text,
            font.sub(svg_font_src, "image/png;base64,iVBORw0K") + text,
            "<style>text { content: \"#{font[/@.*\}/]}\" }</style>#{text}",
            font.gsub("style>", "text>"), truncated + text].map do |body|
      "data:image/svg+xml;base64,#{Base64.strict_encode64(svg.call(body))}"
    end
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:
      :no-isobib:

      == Clause

      image::nofont.svg[fonts=embedded]

      image::nofont.svg[fonts=document]

      image::spec/assets/rice_image1.png[fonts=embedded]

      #{data.map { |d| "image::#{d}[fonts=embedded]" }.join("\n\n")}

      [altmedia,fonts=embedded]
      --
      default:: image:nofont.svg[]
      --
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors.scan("has text but no embedded fonts").size).to eq 10
    off = input.sub(":no-pdf:", ":svg-conform-profile: none\n:no-pdf:")
    expect(convert_and_capture_errors(off))
      .not_to include("has text but no embedded fonts")
  ensure
    FileUtils.rm_f "nofont.svg"
  end

  { "a mapped glyph" => "<glyph unicode='a' d='M0 0h5v5z'/>",
    "only a missing glyph" => "" }.each do |description, glyph|
    it "checks an inline SVG font with #{description} under svg:base" do
      svg = <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9">
          <defs>
            <font id="f" horiz-adv-x="9">
              <font-face font-family="a" units-per-em="9"/>
              <missing-glyph d="M0 0h5v5z"/>
              #{glyph}
            </font>
          </defs>
          <text x="1" y="9" font-family="a">a</text>
        </svg>
      SVG
      input = <<~INPUT
        #{VALIDATING_BLANK_HDR.rstrip}
        :svg-conform-profile: svg:base

        == Clause

        image::data:image/svg+xml;base64,#{Base64.strict_encode64(svg)}[fonts=embedded]
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors.scan(/^STANDOC_80 /).size).to eq(glyph.empty? ? 1 : 0)
    end
  end

  it "accepts quoted SVG font data with CSS line continuations" do
    data = Base64.strict_encode64(svg_font_bytes)
    wrapped = data.scan(/.{1,76}/).join("\\\n")
    File.write("wrapped.svg", svg_with_font(wrapped))
    File.write("unwrapped.svg", svg_with_font(data))
    input = <<~INPUT
      #{VALIDATING_BLANK_HDR}
      == Clause

      image::wrapped.svg[fonts=embedded]

      image::unwrapped.svg[fonts=embedded]
    INPUT
    expect(convert_and_capture_errors(input)).not_to include("STANDOC_80")
  ensure
    FileUtils.rm_f %w[wrapped.svg unwrapped.svg]
  end

  it "warns for percent-encoded SVG sources without rewriting their URI" do
    converter = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    validator = Metanorma::Standoc::Validate.new(converter)
    svg = "<svg xmlns='http://www.w3.org/2000/svg'><text>a</text></svg>"
    encoded = URI::DEFAULT_PARSER.escape(svg, /[^a-zA-Z0-9]/)
    uri = "data:image/svg+xml,#{encoded}"
    doc = Moxml.parse(<<~XML)
      <figure>
        <image fonts="embedded" mimetype="image/svg+xml" src="#{uri}"/>
      </figure>
    XML
    expect(validator.svg_lacks_fonts?(doc.at("//image"))).to be true
    expect(doc.at("//image")["src"]).to eq(uri)
  end

  it "keeps each altmedia SVG's font choice through validation and presentation" do
    File.write("with-font.svg", svg_with_font)
    File.write("no-font.svg", <<~SVG)
      <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9">
        <text x="1" y="9">a</text>
      </svg>
    SVG
    input = <<~INPUT
      #{VALIDATING_BLANK_HDR.sub(':nodoc:', ':no-pdf:')}
      == Clause

      [altmedia]
      --
      default:: image:no-font.svg[fonts=embedded]
      pdf:: image:with-font.svg[fonts=embedded]
      --

      [altmedia,fonts=embedded]
      --
      default:: image:no-font.svg[fonts=document]
      pdf:: image:with-font.svg[]
      --
    INPUT
    errors = convert_and_capture_errors(input)
    report = JSON.parse(File.read("test.diagnostics.json"))
    warnings = report["diagnostics"].select { |d| d["rule_id"] == "STANDOC_80" }
    semantic = Nokogiri::XML(File.read("test.xml"))
    presentation = Nokogiri::XML(File.read("test.presentation.xml"))
    aggregate_failures do
      first = semantic.at("//xmlns:figure")
      expect(warnings.map { |d| d["node_id"] }).to eq([first["id"]])
      expect(errors).not_to include('attribute "fonts" not allowed')
      [semantic, presentation].each do |doc|
        sources = doc.xpath("//xmlns:altsource")
        expect(sources.map { |s| [s["tag"], s["fonts"]] }).to eq(
          [["default", "embedded"], ["pdf", "embedded"],
           ["default", "document"], ["pdf", nil]],
        )
      end
      wrappers = presentation.xpath("//xmlns:altsource/xmlns:image")
      expect(wrappers.map { |i| i["fonts"] })
        .to eq(%w[embedded embedded document embedded])
    end
  ensure
    FileUtils.rm_f %w[with-font.svg no-font.svg]
  end

  it "requires a family and an embedded src in the same SVG font rule" do
    converter = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    validator = Metanorma::Standoc::Validate.new(converter)
    src = "src: url('data:#{svg_font_src}')"
    expect(validator.css_embeds_font?("@font-face { font-family: a; #{src} }"))
      .to be true
    expect(validator.css_embeds_font?("@font-face { #{src} }")).to be false
    expect(validator.css_embeds_font?("@font-face { font-family: ''; #{src} }"))
      .to be false
    expect(validator.css_embeds_font?("@font-face { font-family: a; } " \
                                      "@font-face { #{src} }")).to be false
  end

  it "rejects a truncated WOFF2 even when its declared length matches" do
    converter = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    validator = Metanorma::Standoc::Validate.new(converter)
    partial = svg_font_bytes[0, svg_font_bytes.size / 2]
    partial[8, 4] = [partial.bytesize].pack("N")
    expect(validator.font_data_uri?("data:#{svg_font_src(partial)}")).to be false
  end

  it "warns and finishes conversion for a truncated embedded TrueType font" do
    ttf = svg_font_with_cmap(3, 1, 6)
    expect_missing_svg_font(ttf.byteslice(0, 100), "ttf")
  end

  it "warns and finishes conversion for an oversized WOFF2 compressed block" do
    woff2 = svg_font_bytes
    # The compressed block cannot occupy the entire file, including its header.
    woff2[20, 4] = [woff2.bytesize].pack("N")
    expect_missing_svg_font(woff2, "woff2")
  end

  it "treats EINVAL while reading an embedded WOFF2 as a missing font" do
    # Reproduce the platform-specific read failure without a multi-GB read.
    allow(Fontisan::FontLoader).to receive(:load).and_raise(Errno::EINVAL)
    expect_missing_svg_font(svg_font_bytes, "woff2")
  end

  # These single-byte changes leave the WOFF2 header lengths intact but
  # cause Fontisan to raise NoMethodError or TypeError while reading tables.
  { 49 => 79, 69 => 2, 208 => 117, 210 => 121 }.each do |offset, value|
    it "warns and finishes conversion for WOFF2 corruption at byte #{offset}" do
      woff2 = svg_font_bytes
      woff2.setbyte(offset, value)
      expect_missing_svg_font(woff2, "woff2")
    end
  end

  # Give the same glyph in TestBox a single cmap in each encoding.
  [[3, 0, 4], [3, 1, 6], [1, 0, 6], [1, 0, 0]].each do |platform, encoding, format|
    it "accepts an embedded font with just cmap #{platform}/#{encoding} format #{format}" do
      converter = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
      validator = Metanorma::Standoc::Validate.new(converter)
      bytes = svg_font_with_cmap(platform, encoding, format)
      uri = "data:font/ttf;base64,#{Base64.strict_encode64(bytes)}"
      expect(validator.font_data_uri?(uri)).to be true
    end
  end

  it "accepts complete embedded WOFF2 data with or without base64 padding" do
    converter = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    validator = Metanorma::Standoc::Validate.new(converter)
    uri = "data:#{svg_font_src}"
    expect(validator.font_data_uri?(uri)).to be true
    expect(validator.font_data_uri?(uri.delete_suffix("=="))).to be true
    expect(validator.font_data_uri?(uri.delete_suffix("="))).to be false
  end

  { "document" => 1, "embedded" => 2 }.each do |second, warnings|
    it "checks both nested SVGs when the second uses #{second} fonts" do
      svg = <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9">
          <a href="http://foo"><text x="1" y="9">a</text></a>
        </svg>
      SVG
      File.write("first-map.svg", svg)
      File.write("second-map.svg", svg)
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :no-pdf:
        :no-isobib:

        == Clause

        [[a]]
        === A

        [.svgmap]
        ====
        .F
        =====
        image::first-map.svg[fonts=embedded]

        image::second-map.svg[fonts=#{second}]
        =====

        * <<a,x>>; http://foo
        ====
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors.scan(/^STANDOC_80 /).size).to eq warnings
      files = %w[test.xml test.presentation.xml]
      files.each do |file|
        doc = Nokogiri::XML(File.read(file)).remove_namespaces!
        images = doc.xpath("//figure/figure/image[svg]")
        expect(images.map { |image| image["fonts"] }).to eq(["embedded", second])
        expect(images.first.at("./svg/a")["href"]).to eq("#a")
      end
    ensure
      FileUtils.rm_f %w[first-map.svg second-map.svg]
    end
  end

  it "preserves explicit svgmap font sources and warns only for embedded" do
    File.write("map-text.svg", <<~SVG)
      <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9">
        <text x="1" y="9">a</text>
      </svg>
    SVG
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:
      :no-isobib:

      == Clause

      [[a]]
      === A

      [.svgmap]
      ====
      image::map-text.svg[fonts=embedded]

      * <<a,x>>; http://foo
      ====

      [.svgmap]
      ====
      image::map-text.svg[fonts=document]

      * <<a,x>>; http://foo
      ====
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors.scan(/^STANDOC_80 /).size).to eq 1
    %w[test.xml test.presentation.xml].each do |file|
      doc = Nokogiri::XML(File.read(file)).remove_namespaces!
      images = doc.xpath("//figure/image[svg]")
      expect(images.map { |i| i["fonts"] }).to eq(%w[embedded document])
    end
  ensure
    FileUtils.rm_f "map-text.svg"
  end

  it "validates SVG in svgmap context" do
    FileUtils.cp "spec/fixtures/action_schemaexpg1.svg",
                 "action_schemaexpg1.svg"
    # checks the SVG messages, not the build gate: the first document's
    # svgmap link to ref1 is a broken xref (STANDOC_38, STANDOC_75)
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:
      :validation-warning: STANDOC_38, STANDOC_75

      [svgmap%unnumbered,number=8,subsequence=A,keep-with-next=true,keep-lines-together=true]
      ====
      * <<ref1,Computer>>; http://www.example.com
      ====
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).not_to include("Corrupt SVG image detected")
    expect(errors).not_to include("SVG image warning")
    expect(File.exist?("test.xml")).to be true

    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      [[ref1]]
      .SVG title
      [.svgmap]
      ====
      image::action_schemaexpg1.svg[]

      * <<ref1,Computer>>; mn://action_schema
      * http://www.example.com[Phone]; http://www.example.com
      ====
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).not_to include("Corrupt SVG image detected")
    expect(errors).not_to include("SVG image warning")
    expect(errors).not_to include("SVG unresolved internal reference")
    expect(File.exist?("test.xml")).to be true

    # the svgmap link to ref1 is again a broken xref
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:
      :validation-warning: STANDOC_38, STANDOC_75

      [[ref2]]
      [svgmap%unnumbered,number=8,subsequence=A,keep-with-next=true,keep-lines-together=true]
      ====
      [alt=Workmap]
      image::action_schemaexpg1.svg[]

      * <<ref1,Computer>>; mn://action_schema
      * http://www.example.com[Phone]; mn://basic_attribute_schema
      * <<express:action_schema:action_schema.basic,Coffee>>; mn://support_resource_schema
      ====
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).not_to include("Corrupt SVG image detected")
    expect(errors).not_to include("SVG image warning")
    # The svgmap carries eref targets, so it survives cleanup as the
    # wrapper of its diagram: the diagram is a machine-generated emission
    # and its SvgConform validation (including the internal reference
    # check) is skipped. See "skips SvgConform validation of
    # svgmap-emitted diagrams".
    expect(errors).not_to include("SVG unresolved internal reference")
    expect(File.exist?("test.xml")).to be true
  end

  it "skips SvgConform validation of svgmap-emitted diagrams" do
    FileUtils.rm_rf "test.xml"
    FileUtils.cp "spec/fixtures/gibberish.svg", "gibberish.svg"

    # Wrapped in a surviving svgmap (one with eref targets), the diagram
    # is a machine-generated emission, not an author asset: SvgConform
    # validation and remediation are skipped for it.
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      [[ref2]]
      [svgmap%unnumbered,number=8,subsequence=A,keep-with-next=true,keep-lines-together=true]
      ====
      [alt=Workmap]
      image::gibberish.svg[]

      * <<express:action_schema:action_schema.basic,Coffee>>; mn://support_resource_schema
      ====
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).not_to include("Corrupt SVG image detected")
    expect(errors).not_to include("SVG image warning")
    expect(errors).not_to include("could not be fixed")
    expect(File.exist?("test.xml")).to be true
  end

  it "still validates author SVG images outside svgmap" do
    FileUtils.rm_rf "test.xml"
    FileUtils.cp "spec/fixtures/gibberish.svg", "gibberish.svg"

    # The same invalid SVG asset, referenced as a plain author image,
    # keeps being validated. Message text only, not the build gate.
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:
      :validation-warning: STANDOC_56

      .SVG title
      image::gibberish.svg[]
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).to include("Corrupt SVG image detected")
  end

  it "validates SVG by profile" do
    FileUtils.rm_rf "test.xml"
    FileUtils.cp "spec/fixtures/IETF-test.svg",
                 "IETF-test.svg"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      [[ref1]]
      .SVG title
      image::IETF-test.svg[]
    INPUT

    errors = convert_and_capture_errors(input)
    expect(errors).not_to include("Corrupt SVG image detected")

    FileUtils.rm_rf "test.xml"
    errors = convert_and_capture_errors(
      input.sub(":no-pdf:",
                ":svg-conform-profile: metanorma\n:no-pdf:"),
    )
    expect(errors).not_to include("Corrupt SVG image detected")

    FileUtils.rm_rf "test.xml"
    # message text only, not the build gate
    errors = convert_and_capture_errors(
      input.sub(":no-pdf:",
                ":svg-conform-profile: svg:svg_1_2_rfc\n" \
                ":validation-warning: STANDOC_56\n:no-pdf:"),
    )
    expect(errors).to include("Corrupt SVG image detected")
  end

  # clip-path on g (and the other container elements) is valid SVG: drawing
  # tools like MyDraw and Visio export it routinely. It was rejected when
  # bundles resolved the stale svg_conform 0.1.x profile, metanorma-pdfa#106.
  it "accepts clip-path presentation attribute on g elements" do
    FileUtils.rm_rf "test.xml"
    FileUtils.cp "spec/fixtures/clip_path_group.svg",
                 "clip_path_group.svg"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      [[ref1]]
      .SVG title
      image::clip_path_group.svg[]
    INPUT

    errors = convert_and_capture_errors(input)
    expect(errors).not_to include("clip-path")
    expect(errors).not_to include("Corrupt SVG image detected")

    FileUtils.rm_rf "test.xml"
    errors = convert_and_capture_errors(
      input.sub(":no-pdf:",
                ":svg-conform-profile: metanorma\n:no-pdf:"),
    )
    expect(errors).not_to include("clip-path")
    expect(errors).not_to include("Corrupt SVG image detected")
    expect(File.exist?("test.xml")).to be true
  end

  # opacity and clip-rule are valid SVG presentation attributes on g; the
  # owned metanorma profile carries both (claricle/svg_conform#130).
  it "accepts opacity and clip-rule presentation attributes on g elements" do
    FileUtils.rm_rf "test.xml"
    FileUtils.cp "spec/fixtures/opacity_clip_rule_group.svg",
                 "opacity_clip_rule_group.svg"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      [[ref2]]
      .SVG title
      image::opacity_clip_rule_group.svg[]
    INPUT

    errors = convert_and_capture_errors(input)
    # Assert on engine verdicts, not raw text: the fixture filename
    # contains "opacity" and lands in schema-error paths.
    expect(errors).not_to include("Corrupt SVG image detected")
    expect(errors).not_to include("SVG image warning")
    expect(File.exist?("test.xml")).to be true
  end

  # Text-as-path is an advisory, not an error: vector-traced logos are
  # legitimate input. The owned metanorma profile declares it
  # severity: warning, honored since svg_conform 0.2.7.
  it "reports text-as-path as a warning, never as a corrupt-SVG error" do
    FileUtils.rm_rf "test.xml"
    FileUtils.cp "spec/fixtures/text_as_path_outline.svg",
                 "text_as_path_outline.svg"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      [[ref3]]
      .SVG title
      image::text_as_path_outline.svg[]
    INPUT

    errors = convert_and_capture_errors(input)
    # The engine classifies text-as-path as a warning (severity:
    # warning is hardcoded in the requirement): it surfaces as an SVG
    # image warning, never as a corrupt-SVG error.
    expect(errors).to include("SVG image warning")
    expect(errors).not_to include("Corrupt SVG image detected")
    expect(File.exist?("test.xml")).to be true
  end

  it "repairs SVG error" do
    FileUtils.rm_rf "test.xml"
    FileUtils.cp "spec/fixtures/missing_viewbox.svg",
                 "missing_viewbox.svg"
    expect(File.read("missing_viewbox.svg"))
      .not_to include("viewBox=")
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      [[ref1]]
      .SVG title
      image::missing_viewbox.svg[]

      image::missing_viewbox.svg[]
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).to include("Corrupt SVG image detected")
    expect(errors).to include("error found")
    expect(errors).to include("fix attempted")
    expect(errors).not_to include("could not be fixed")
    expect(errors).not_to include("SVG image warning")
    expect(File.exist?("test.xml")).to be true
    expect(File.read("test.xml").scan("viewBox=").count).to be >= 2
  end

  it "fails to repair SVG error" do
    FileUtils.rm_rf "test.xml"
    FileUtils.cp "spec/fixtures/gibberish.svg",
                 "gibberish.svg"
    # message text only, not the build gate
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:
      :validation-warning: STANDOC_56

      [[ref1]]
      .SVG title
      image::gibberish.svg[]
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).to include("Corrupt SVG image detected")
    expect(errors).to include("error found")
    expect(errors).to include("fix attempted")
    expect(errors).to include("could not be fixed")
    # report only once, the second instance is retrieved from cache
    expect(errors.scan("could not be fixed").count).to eq(1)
    expect(errors).not_to include("SVG image warning")
    expect(File.exist?("test.xml")).to be true
  end

  it "warns and aborts if images does not exist" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      == Clause
      image::spec/assets/nonexistent.png[]

    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors]).to include("Image not found")
    expect(result[:xml_exists]).to be false
  end

  it "warns of explicit style set on ordered list" do
    errors = convert_and_capture_errors(<<~"INPUT")
      #{VALIDATING_BLANK_HDR}

      == Clause
      [arabic]
      . A
    INPUT
    expect(errors).to include("Style override set for ordered list")

    errors = convert_and_capture_errors(<<~"INPUT")
      #{VALIDATING_BLANK_HDR}

      == Clause
      . A
    INPUT
    expect(errors).not_to include("Style override set for ordered list")
  end

  it "warns if two identical term designations in the same term" do
    FileUtils.rm_f "test.xml"

    input = <<~INPUT
      #{VALIDATING_BLANK_HDR}

      == Terms and Definitions

      === Term1

      preferred:[Term1]
    INPUT
    errors = convert_and_capture_errors(input)
    expect(errors).to include("Removed duplicate designation Term1")
  end

  it "warns if two identical preferred term designations" do
    FileUtils.rm_f "test.xml"
    # message text only, not the build gate: STANDOC_24 is reclassified
    # to warning in both fixtures

    begin
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :validation-warning: STANDOC_24

        == Terms and Definitions

        [[a]]
        === Term1

        [[b]]
        === Term1
      INPUT
      errors = nil
      expect do
        errors = convert_and_capture_errors(input)
      end.not_to raise_error(SystemExit)
    rescue SystemExit
    end
    expect(errors)
      .to include("Term Term1 occurs twice as preferred designation: a, b")

    FileUtils.rm_f "test.xml"

    begin
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :validation-warning: STANDOC_24

        == Terms and Definitions

        [[a]]
        === Term1

        [[b]]
        === Term2

        preferred:[Term1]
      INPUT
      errors = nil
      expect do
        errors = convert_and_capture_errors(input)
      end.not_to raise_error(SystemExit)
    rescue SystemExit
    end
    expect(errors)
      .to include("Term Term1 occurs twice as preferred designation: a, b")
  end

  it "warns if image is too big for Data URI encoding" do
    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    begin
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:

        == Clause

        image::spec/assets/Sample-jpg-image-15mb.jpeg[]
      INPUT
      expect do
        Asciidoctor.convert(input, *OPTIONS)
      end.to raise_error(SystemExit)
    rescue SystemExit
    end
    expect(diagnostics_text)
      .to include("Image too large for Data URI encoding")

    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    begin
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :data-uri-image: false

        == Clause

        image::spec/assets/Sample-jpg-image-15mb.jpeg[]
      INPUT
      expect do
        Asciidoctor.convert(input, *OPTIONS)
      end.not_to raise_error(SystemExit)
    rescue SystemExit
    end

    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    begin
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :data-uri-maxsize: 25000000

        == Clause

        image::spec/assets/Sample-jpg-image-15mb.jpeg[]
      INPUT
      expect do
        Asciidoctor.convert(input, *OPTIONS)
      end.not_to raise_error(SystemExit)
    rescue SystemExit
    end

    FileUtils.rm_f "test.xml"
    FileUtils.rm_f "test.diagnostics.json"
    begin
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :data-uri-maxsize: 5000000

        == Clause

        image::spec/assets/Sample-jpg-image-15mb.jpeg[]
      INPUT
      expect do
        Asciidoctor.convert(input, *OPTIONS)
      end.to raise_error(SystemExit)
    rescue SystemExit
    end
    expect(diagnostics_text)
      .to include("Image too large for Data URI encoding")
  end

  it "aborts if improperly nested sourcecode markup" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      == Clause
      [source]
      ----
      {{{_... Any other entries, such as {{{*Info*}}} and {{{*Encrypt*}}} ... %(part 9)_}}}
      ----

    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors]).to include("Improperly nested sourcecode markup")
    expect(result[:xml_exists]).to be false
  end

  it "aborts if unclosed sourcecode markup" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :no-pdf:

      == Clause
      [source]
      ----
      foo {{{ bar
      ----

    INPUT
    result = convert_and_expect_abort(input)
    expect(result[:errors]).to include("Unbalanced sourcecode markup")
    expect(result[:xml_exists]).to be false
  end

  # The empty-block fixtures check the message text, not the build gate:
  # each reclassifies STANDOC_39 to warning.
  context "warns of empty elements: " do
    it "notes" do
      FileUtils.rm_f "test.xml"

      input = <<~INPUT
        #{validating_hdr_warning('STANDOC_39')}

        .Caption
        [NOTE]
        --

        --
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).to include(%(note is empty))

      input = <<~INPUT
        #{VALIDATING_BLANK_HDR}

        [[a]]
        [NOTE]
        --
        <<a>>
        --
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).not_to include(%(note is empty))
    end

    it "note holding only an image" do
      FileUtils.rm_f "test.xml"

      input = <<~INPUT
        #{VALIDATING_BLANK_HDR}

        [NOTE]
        --
        image::spec/examples/rice_images/rice_image3_1.png[]
        --
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).not_to include(%(note is empty))
    end

    it "examples" do
      FileUtils.rm_f "test.xml"

      input = <<~INPUT
        #{validating_hdr_warning('STANDOC_39')}

        .Caption
        ====

        ====
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).to include(%(example is empty))

      input = <<~INPUT
        #{VALIDATING_BLANK_HDR}

        ====
        A
        ====
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).not_to include(%(example is empty))
    end

    it "admonitions" do
      FileUtils.rm_f "test.xml"

      input = <<~INPUT
        #{validating_hdr_warning('STANDOC_39')}

        .Caption
        [WARNING]
        --

        --
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).to include(%(admonition is empty))

      input = <<~INPUT
        #{VALIDATING_BLANK_HDR}

        [WARNING]
        --
        A
        --
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).not_to include(%(admonition is empty))
    end

    it "figures" do
      FileUtils.rm_f "test.xml"

      input = <<~INPUT
        #{validating_hdr_warning('STANDOC_39')}

        .Caption
        [figure]
        ====

        ====
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).to include(%(figure is empty))

      input = <<~INPUT
        #{VALIDATING_BLANK_HDR}

        [figure]
        ====
        image::spec/examples/rice_images/rice_image3_1.png[]
        ====
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).not_to include(%(figure is empty))
    end

    it "quotes" do
      FileUtils.rm_f "test.xml"

      input = <<~INPUT
        #{validating_hdr_warning('STANDOC_39')}

        .Caption
        ____

        ____
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).to include(%(quote is empty))

      input = <<~INPUT
        #{VALIDATING_BLANK_HDR}

        ____
        A
        ____
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).not_to include(%(quote is empty))
    end

    it "literals" do
      FileUtils.rm_f "test.xml"

      input = <<~INPUT
        #{validating_hdr_warning('STANDOC_39')}

        .Caption
        ....

        ....
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).to include(%(pre is empty))

      input = <<~INPUT
        #{VALIDATING_BLANK_HDR}

        ....
        A
        ....
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).not_to include(%(pre is empty))
    end

    it "sourcecodes" do
      FileUtils.rm_f "test.xml"

      input = <<~INPUT
        #{validating_hdr_warning('STANDOC_39')}

        .Caption
        [source,ruby]
        ----

        ----
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).to include(%(sourcecode is empty))

      input = <<~INPUT
        #{VALIDATING_BLANK_HDR}

        [source]
        ----
        &nbsp;
        ----
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).not_to include(%(sourcecode is empty))
    end

    it "formulas" do
      FileUtils.rm_f "test.xml"

      input = <<~INPUT
        #{validating_hdr_warning('STANDOC_39')}

        .Caption
        [stem]
        ++++

        ++++
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).to include(%(formula is empty))

      input = <<~INPUT
        #{VALIDATING_BLANK_HDR}

        [stem]
        ++++
        1
        ++++
      INPUT
      errors = convert_and_capture_errors(input)
      expect(errors).not_to include(%(formula is empty))
    end
  end

  it "logs a fatal error on empty index term" do
    FileUtils.rm_f "test.diagnostics.json"
    input = <<~INPUT
      #{VALIDATING_BLANK_HDR}

      == Clause

      Text with (( )) empty index markup.
    INPUT
    begin
      expect do
        Asciidoctor.convert(input, *OPTIONS)
      end.to raise_error(SystemExit)
    rescue SystemExit, RuntimeError
    end
    f = diagnostics_text
    expect(f).to include("STANDOC_64")
    expect(f).to include("Empty index term")
  end

  it "does not trigger empty-index error when (( )) is escaped" do
    FileUtils.rm_f "test.diagnostics.json"
    input = <<~INPUT
      #{VALIDATING_BLANK_HDR}

      == Clause

      Text with \\(( )) literal parens, not an index macro.
    INPUT
    out = Asciidoctor.convert(input, *OPTIONS)
    expect(out).not_to include("<index")
    expect(out).to include("(( ))")
  end

  it "does not trigger empty-index error on index terms wrapped in formatting" do
    FileUtils.rm_f "test.diagnostics.json"
    input = <<~INPUT
      #{VALIDATING_BLANK_HDR}

      == Clause

      distribution(((distribution,_a priori_))) in running text,
      and an italics-only term a priori(((_a priori_))).
    INPUT
    out = Asciidoctor.convert(input, *OPTIONS)
    expect(out).to include("<index")
    f = File.exist?("test.diagnostics.json") ? diagnostics_text : ""
    expect(f).not_to include("Empty index term")
  end

  it "validates MathML in <stem> against the embedded MathML grammar (basicdoc-models#35)" do
    FileUtils.rm_f "test.diagnostics.json"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      stem:[sqrt(2)]
    INPUT
    xml = Asciidoctor.convert(input, *OPTIONS)
    expect(xml).to include("<math")
    err = File.exist?("test.diagnostics.json") ? diagnostics_text : ""
    # Regression guard for basicdoc-models#35: the embedded W3C MathML grammar
    # must not reintroduce jing's namespace-blind "conflicting ID-types" schema
    # error (suppressed via id_check: false in the Schema validator).
    expect(err).not_to include("conflicting ID-types")
  end

  it "parses docstage-valid into the converter and copies it to validators" do
    input = <<~INPUT
      = Document title
      Author
      :novalid:
      :no-isobib:
      :docstage-valid: draft, published
    INPUT
    conv = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    conv.init(Asciidoctor.load(input, *OPTIONS))
    expect(conv.docstage_valid).to eq %w(draft published)
    v = Metanorma::Standoc::Validate.new(conv)
    expect(v.instance_variable_get(:@docstage_valid))
      .to eq %w(draft published)

    conv = Metanorma::Standoc::Converter.new(:standoc, *OPTIONS)
    conv.init(Asciidoctor.load(input.sub(/:docstage-valid:.*\n/, ""),
                               *OPTIONS))
    expect(conv.docstage_valid).to be_nil
  end

  describe "MathML validation memoisation" do
    let(:converter) { Metanorma::Standoc::Converter.new(:standoc, {}) }
    let(:validator) { Metanorma::Standoc::Validate.new(converter) }

    let(:mathml_doc) do
      Nokogiri::XML(<<~XML)
        <root>
          <formula>
            <math xmlns="http://www.w3.org/1998/Math/MathML"><mi>x</mi></math>
          </formula>
          <formula>
            <math xmlns="http://www.w3.org/1998/Math/MathML"><mi>x</mi></math>
          </formula>
        </root>
      XML
    end

    let(:invalid_mathml_doc) do
      Nokogiri::XML(<<~XML)
        <root>
          <formula>
            <math xmlns="http://www.w3.org/1998/Math/MathML"><mi>y</mi></math>
          </formula>
          <formula>
            <math xmlns="http://www.w3.org/1998/Math/MathML"><mi>y</mi></math>
          </formula>
        </root>
      XML
    end

    it "round-trips identical MathML once" do
      expect(Plurimath::Math).to receive(:parse).once.and_call_original
      validator.math_validate(mathml_doc)
      expect(converter.log.diagnostics).to be_empty
    end

    it "scopes the round-trip memo to the validator" do
      expect(Plurimath::Math).to receive(:parse).twice.and_call_original
      validator.math_validate(mathml_doc)
      Metanorma::Standoc::Validate.new(converter).math_validate(mathml_doc)
    end

    it "logs an error per element while parsing distinct MathML once" do
      expect(Plurimath::Math).to receive(:parse).once
        .and_raise(StandardError, "bad math")
      validator.math_validate(invalid_mathml_doc)
      diagnostics = converter.log.diagnostics
      expect(diagnostics.size).to eq 2
      expect(diagnostics.map(&:rule_id)).to eq %w(STANDOC_33 STANDOC_33)
      expect(diagnostics.map(&:message))
        .to all(include("Invalid MathML"))
    end
  end

  private

  # TestBox contains a single rectangular glyph mapped to "a".
  def svg_font_bytes
    File.binread("spec/fixtures/box.woff2")
  end

  def expect_missing_svg_font(bytes, format)
    svg = svg_with_font(Base64.strict_encode64(bytes), format)
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        File.write("corrupt.svg", svg)
        errors = convert_and_capture_errors(<<~INPUT)
          #{VALIDATING_BLANK_HDR.sub(':nodoc:', ':no-pdf:')}
          == Clause

          image::corrupt.svg[fonts=embedded]
        INPUT
        expect_font_warning_and_outputs(errors)
      end
    end
  end

  def expect_font_warning_and_outputs(errors)
    expect(errors.scan(/^STANDOC_80 /).size).to eq 1
    expect(errors).not_to include("STANDOC_50")
    %w[test.xml test.presentation.xml test.html test.docx].each do |file|
      expect(File.size(file)).to be_positive
    end
  end

  def svg_with_font(data = Base64.strict_encode64(svg_font_bytes),
                    format = "woff2")
    <<~SVG
      <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9">
        <style>@font-face { font-family: a; src: url("data:font/#{format};base64,#{data}"); }</style>
        <text x="1" y="9" font-family="a">a</text>
      </svg>
    SVG
  end

  def svg_font_with_cmap(platform, encoding, format)
    tables = Fontisan::FontLoader.load("spec/fixtures/box.woff2").table_data.dup
    header = [0, 1, platform, encoding, 12].pack("n4N")
    tables["cmap"] = header + single_glyph_subtable(format, tables["cmap"])
    Fontisan::SfntBuilder.build(flavor: 0x10000, tables: tables.sort.to_h)
  end

  def single_glyph_subtable(format, cmap)
    case format
    when 0 then [0, 262, 0, 1].pack("n3x97Cx158") # 'a' => glyph 1
    when 6 then [6, 12, 0, 97, 1, 1].pack("n*")
    when 4
      # Change TestBox's first segment from 'a' to the symbol at U+F04A.
      table = cmap[12..]
      table[14, 2] = table[20, 2] = [0xF04A].pack("n")
      table[24, 2] = [1 - 0xF04A].pack("n")
      table
    end
  end

  def svg_font_src(bytes = svg_font_bytes)
    "font/woff2;base64,#{Base64.strict_encode64(bytes)}"
  end

  def mock_plurimath_error(times)
    expect(Plurimath::Math)
      .to receive(:parse) do
        raise(StandardError)
      end.exactly(times).times
  end
end
