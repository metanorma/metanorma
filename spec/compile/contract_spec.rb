# frozen_string_literal: true

require_relative "../spec_helper"
require "base64"
require "digest"
require "fileutils"
require "json"
require "stringio"
require "tmpdir"

RSpec.describe Metanorma::Compile::Contract do
  let(:source_text) do
    <<~ADOC
      = Contract Test
      :docnumber: 123
      :copyright-year: 2026
      :copyright-holder: Acme
      :no-isobib:

      == Scope
      This is the scope.

      == Clause
      A paragraph with *bold* text.
    ADOC
  end

  def write_source(dir, text: source_text, name: "document.adoc")
    File.join(dir, name).tap { |path| File.write(path, text) }
  end

  def capture_io
    previous_stdout = $stdout
    previous_stderr = $stderr
    stdout = StringIO.new
    stderr = StringIO.new
    $stdout = stdout
    $stderr = stderr
    result = yield
    [result, stdout.string, stderr.string]
  ensure
    $stdout = previous_stdout
    $stderr = previous_stderr
  end

  def with_tmpdir(dir)
    previous = ENV.fetch("TMPDIR", nil)
    ENV["TMPDIR"] = dir
    yield
  ensure
    ENV["TMPDIR"] = previous
  end

  def in_private_dirs
    Dir.mktmpdir("contract-source-") do |src_dir|
      Dir.mktmpdir("contract-cwd-") do |cwd|
        Dir.mktmpdir("contract-tmp-") do |tmp|
          yield src_dir, cwd, tmp
        end
      end
    end
  end

  def expect_no_compile_files(dir)
    expect(
      Dir.glob(File.join(dir,
                         "*.{xml,html,htm,pdf,doc,docx,json,rxl,abort}")),
    ).to be_empty
    expect(Dir.glob(File.join(dir, "*.diagnostics.json"))).to be_empty
  end

  it "compiles XML to an in-memory artifact with metadata and no " \
     "filesystem side effects" do
    in_private_dirs do |src_dir, cwd, tmp|
      text = source_text.sub(
        ":no-isobib:\n",
        ":no-isobib:\n" \
        ":mn-relaton-output-file: contract-side-relaton.xml\n",
      ) + "\ninclude::included.adoc[]\n"
      source = write_source(src_dir, text: text)
      File.write(File.join(src_dir, "included.adoc"),
                 "Included sibling content.\n")
      before_source = Dir.children(src_dir).sort
      contract = Metanorma::Compile::Contract.new(
        document: source,
        flavor: "generic",
        frontend: "model",
        outputs: ["xml", "html"],
        options: { agree_to_terms: true, install_fonts: false },
      )

      result, out, err = Dir.chdir(cwd) do
        with_tmpdir(tmp) do
          capture_io { contract.compile }
        end
      end

      expect(out).to eq ""
      expect(err).to eq ""
      expect(result).to be_a(Metanorma::Compile::Contract::Result)
      expect(result.status).to eq "ok"
      expect(result.ok?).to be true
      expect(result.failed?).to be false
      expect(result.errors).to be_empty
      expect(result.error_diagnostics).to be_empty

      artifact = result.artifact(:xml)
      expect(artifact).not_to be_nil
      expect(result[:xml]).to equal artifact
      expect(result.artifact_names).to eq ["document.xml", "document.html"]
      expect(result.artifacts.map(&:format)).to eq ["xml", "html"]
      expect(artifact.format).to eq "xml"
      expect(artifact.name).to eq "document.xml"
      expect(artifact.media_type).to eq "application/xml"
      expect(artifact.semantics).to eq "semantic-xml"
      expect(artifact.model_flavor).to eq "generic"
      expect(artifact.content).to include("<metanorma")
      expect(artifact.content).to include("Contract Test")
      expect(artifact.content).to include("Included sibling content.")
      expect(artifact.bytes).to eq artifact.content
      expect(artifact.size).to eq artifact.content.bytesize
      expect(artifact.digest).to eq Digest::SHA256.hexdigest(artifact.content)
      expect(artifact.digest_algorithm).to eq "sha256"
      expect(artifact.model).to be_a(Metanorma::Generic::Document::Root)
      expect(artifact.document_model).to equal artifact.model

      html_artifact = result.artifact(:html)
      expect(html_artifact).not_to be_nil
      expect(html_artifact.format).to eq "html"
      expect(html_artifact.name).to eq "document.html"
      expect(html_artifact.media_type).to eq "text/html"
      expect(html_artifact.semantics).to eq "html-document"
      expect(html_artifact.model_flavor).to be_nil
      expect(html_artifact.content).to include("<!DOCTYPE html>")
      expect(html_artifact.content).to include("Contract Test")
      expect(html_artifact.content).to include("This is the scope.")
      expect(html_artifact.size).to eq html_artifact.content.bytesize
      expect(html_artifact.digest)
        .to eq Digest::SHA256.hexdigest(html_artifact.content)
      expect(html_artifact.bytes).to eq html_artifact.content
      expect(html_artifact.model).to be_nil

      metadata = result.metadata
      expect(metadata).to be_a(Metanorma::Compile::Contract::Metadata)
      expect(metadata.document).to eq source
      expect(metadata.source_name).to eq "document.adoc"
      expect(metadata.source_digest).to eq Digest::SHA256.file(source).hexdigest
      expect(metadata.requested_flavor).to eq "generic"
      expect(metadata.flavor).to eq "generic"
      expect(metadata.frontend).to eq "model"
      expect(metadata.outputs).to eq ["xml", "html"]
      expect(metadata.validation_enabled).to be true
      expect(metadata.profile).to be false
      expect(metadata.metanorma_version).to eq Metanorma::VERSION
      expect(metadata.duration_seconds).to be > 0
      expect(metadata.timings.map(&:name)).to include("semantic", "xml",
                                                      "html")
      expect(metadata.timings.map(&:completed)).to all(be true)
      expect(result.timings).to eq metadata.timings

      expect(Dir.children(src_dir).sort).to eq before_source
      expect(Dir.children(src_dir).sort)
        .to eq ["document.adoc", "included.adoc"]
      expect(Dir.children(cwd)).to be_empty
      expect(Dir.children(tmp)).to be_empty
      expect_no_compile_files(src_dir)
      expect_no_compile_files(cwd)

      wire = JSON.parse(result.to_json)
      expect(wire["status"]).to eq "ok"
      expect(wire["artifacts"].first["content"])
        .to eq Base64.strict_encode64(artifact.content)
      round_trip =
        Metanorma::Compile::Contract::Result.from_json(result.to_json)
      expect(round_trip.status).to eq "ok"
      expect(round_trip.artifacts.map(&:format)).to eq ["xml", "html"]
      expect(round_trip.artifacts.first.content).to eq artifact.content
      expect(round_trip.artifacts.first.size).to eq artifact.size
      expect(round_trip.artifacts.first.digest).to eq artifact.digest
      expect(round_trip.artifacts.first.model_flavor).to eq "generic"
      expect(round_trip.diagnostics.map(&:rule_id))
        .to eq result.diagnostics.map(&:rule_id)
      expect(round_trip.metadata.flavor).to eq "generic"
      expect(round_trip.metadata.timings.map(&:name))
        .to eq metadata.timings.map(&:name)

      yaml_round_trip = Metanorma::Compile::Contract::Result
        .from_yaml(result.to_yaml)
      expect(yaml_round_trip.artifacts.first.content).to eq artifact.content
      expect(yaml_round_trip.artifacts[1].content)
        .to eq html_artifact.content
    end
  end

  it "returns multiple requested outputs from inline source through the " \
     "class helper" do
    in_private_dirs do |base_dir, cwd, tmp|
      File.write(File.join(base_dir, "included.adoc"),
                 "Inline included content.\n")
      before_base = Dir.children(base_dir).sort
      before_logs = Metanorma.configuration.logs
      text = "#{source_text}\ninclude::included.adoc[]\n"
      result, out, err = Dir.chdir(cwd) do
        with_tmpdir(tmp) do
          capture_io do
            Metanorma::Compile::Contract.compile(
              source: text,
              filename: "inline-document.adoc",
              base_dir: base_dir,
              flavor: "generic",
              outputs: ["xml", "rxl", "json"],
              profile: true,
              options: { agree_to_terms: true, install_fonts: false },
            )
          end
        end
      end

      expect(out).to eq ""
      expect(err).to eq ""
      expect(result.ok?).to be true
      expect(result.artifacts.map(&:format)).to eq ["xml", "rxl", "json"]
      expect(result.artifacts.map(&:name)).to eq [
        "inline-document.xml", "inline-document.rxl", "inline-document.json"
      ]
      expect(result.artifacts.map(&:media_type)).to eq [
        "application/xml", "application/xml", "application/json"
      ]
      expect(result.artifacts.map(&:semantics)).to eq [
        "semantic-xml", "relaton-xml", "metanorma-json"
      ]
      xml, rxl, json = result.artifacts
      expect(xml.content).to include("Contract Test")
      expect(xml.content).to include("Inline included content.")
      expect(rxl.content).to include("<bibdata")
      expect(JSON.parse(json.content)).to be_a(Hash)
      result.artifacts.each do |artifact|
        expect(artifact.size).to eq artifact.content.bytesize
        expect(artifact.digest).to eq Digest::SHA256.hexdigest(artifact.content)
      end
      expect(result.artifact(:rxl)).to equal rxl
      expect(result.artifact("json")).to equal json

      metadata = result.metadata
      expect(metadata.document).to be_nil
      expect(metadata.source_name).to eq "inline-document.adoc"
      expect(metadata.source_digest).to eq Digest::SHA256.hexdigest(text)
      expect(metadata.outputs).to eq ["xml", "rxl", "json"]
      expect(metadata.profile).to be true
      expect(metadata.flavor).to eq "generic"
      expect(Metanorma.configuration.logs).to eq before_logs
      expect(Dir.children(base_dir).sort).to eq before_base
      expect(Dir.children(cwd)).to be_empty
      expect(Dir.children(tmp)).to be_empty
      expect_no_compile_files(base_dir)
      expect_no_compile_files(cwd)
    end
  end

  it "returns binary PDF artifacts for a flavor with a PDF leg" do
    in_private_dirs do |src_dir, cwd, tmp|
      text = <<~ADOC
        = PDF Contract Test
        :docnumber: 1
        :language: en
        :no-isobib:

        == Scope
        This is the scope.
      ADOC
      source = write_source(src_dir, name: "pdf-document.adoc", text: text)

      result, out, err = Dir.chdir(cwd) do
        with_tmpdir(tmp) do
          capture_io do
            Metanorma::Compile::Contract.new(
              document: source,
              flavor: "standoc",
              outputs: ["xml", "pdf"],
              options: { agree_to_terms: true, install_fonts: false },
            ).compile
          end
        end
      end

      expect(out).to eq ""
      expect(err).to eq ""
      expect(result.ok?).to be true
      expect(result.artifacts.map(&:format)).to eq ["xml", "pdf"]
      pdf = result.artifact(:pdf)
      expect(pdf).not_to be_nil
      expect(pdf.name).to eq "pdf-document.pdf"
      expect(pdf.media_type).to eq "application/pdf"
      expect(pdf.semantics).to eq "pdf-document"
      expect(pdf.content.byteslice(0, 5)).to eq "%PDF-"
      expect(pdf.size).to eq pdf.content.bytesize
      expect(pdf.digest).to eq Digest::SHA256.hexdigest(pdf.content)
      expect(pdf.model).to be_nil
      expect(result.artifact(:xml).content).to include("<metanorma")
      expect(Dir.children(src_dir)).to eq ["pdf-document.adoc"]
      expect(Dir.children(cwd)).to be_empty
      expect(Dir.children(tmp)).to be_empty
      expect_no_compile_files(src_dir)
      expect_no_compile_files(cwd)
    end
  end

  it "surfaces validation errors in the result without aborting or " \
     "writing files" do
    in_private_dirs do |src_dir, cwd, tmp|
      source = write_source(
        src_dir,
        name: "bad.adoc",
        text: "= Bad Xref\n:docnumber: 1\n:no-isobib:\n\n" \
              "== Clause\n\n<<a,b>>\n",
      )
      contract = Metanorma::Compile::Contract.new(
        document: source,
        flavor: "generic",
        outputs: ["xml"],
        validation: { enabled: true },
        options: { install_fonts: false },
      )

      result, out, err = Dir.chdir(cwd) do
        with_tmpdir(tmp) do
          capture_io { Metanorma::Compile.compile(contract) }
        end
      end

      expect(out).to eq ""
      expect(err).to eq ""
      expect(result.status).to eq "failed"
      expect(result.ok?).to be false
      expect(result.artifacts).to be_empty
      expect(result.errors).to include("Crossreference target a is undefined")

      diagnostic = result.diagnostics.find { |d| d.rule_id == "STANDOC_38" }
      expect(diagnostic).not_to be_nil
      expect(diagnostic.policy).to eq "error"
      expect(diagnostic.stage).to eq "validation"
      expect(diagnostic.message).to eq "Crossreference target a is undefined"
      expect(result.error_diagnostics.map(&:rule_id)).to include("STANDOC_38")
      expect(result.diagnostics).to include(
        have_attributes(rule_id: "CONTRACT_ARTIFACT_MISSING",
                        policy: "error"),
      )

      expect(Dir.children(src_dir)).to eq ["bad.adoc"]
      expect(Dir.children(cwd)).to be_empty
      expect(Dir.children(tmp)).to be_empty
      expect_no_compile_files(src_dir)
      expect_no_compile_files(cwd)
    end
  end

  it "supports disabling validation and reports a partial result for an " \
     "unsupported format" do
    in_private_dirs do |src_dir, cwd, tmp|
      source = write_source(
        src_dir,
        name: "unsupported.adoc",
        text: "= Unsupported\n:docnumber: 1\n:no-isobib:\n\n" \
              "== Clause\n\n<<a,b>>\n",
      )

      result, out, err = Dir.chdir(cwd) do
        with_tmpdir(tmp) do
          capture_io do
            Metanorma::Compile::Contract.new(
              document: source,
              flavor: "generic",
              outputs: ["xml", "pdf"],
              validation: { enabled: false },
              options: { agree_to_terms: true, install_fonts: false },
            ).compile
          end
        end
      end

      expect(out).to eq ""
      expect(err).to eq ""
      expect(result.status).to eq "partial"
      expect(result.partial?).to be true
      expect(result.artifacts.map(&:format)).to eq ["xml"]
      expect(result.artifacts.first.content).to include("<metanorma")
      expect(result.errors).to include(
        "[metanorma] Error: pdf format is not supported for this standard.",
      )
      expect(result.diagnostics.map(&:rule_id))
        .to include("COMPILE_OUTPUT_ERROR", "CONTRACT_ARTIFACT_MISSING")
      expect(result.diagnostics.select { |d| d.rule_id == "STANDOC_38" })
        .to be_empty
      expect(Dir.children(src_dir)).to eq ["unsupported.adoc"]
      expect(Dir.children(cwd)).to be_empty
      expect(Dir.children(tmp)).to be_empty
      expect_no_compile_files(src_dir)
      expect_no_compile_files(cwd)
    end
  end

  it "returns typed failed results for invalid contracts without " \
     "compiling" do
    missing = Metanorma::Compile.compile(
      Metanorma::Compile::Contract.new(flavor: "generic"),
    )
    expect(missing.status).to eq "failed"
    expect(missing.errors).to include(
      a_string_including("requires `document`"),
    )
    expect(missing.diagnostics.map(&:rule_id))
      .to include("CONTRACT_SOURCE_MISSING")

    conflict = Metanorma::Compile::Contract.new(
      document: "/nonexistent/contract-conflict.adoc",
      source: "= T\n", flavor: "generic"
    ).compile
    expect(conflict.diagnostics.map(&:rule_id))
      .to include("CONTRACT_SOURCE_CONFLICT")

    not_found = Metanorma::Compile::Contract.new(
      document: "/nonexistent/contract-missing.adoc", flavor: "generic",
    ).compile
    expect(not_found.diagnostics.map(&:rule_id))
      .to include("CONTRACT_DOCUMENT_NOT_FOUND")

    bad_extension = Metanorma::Compile::Contract.new(
      source: "= T\n", filename: "document.txt", flavor: "generic",
    ).compile
    expect(bad_extension.diagnostics.map(&:rule_id))
      .to include("CONTRACT_SOURCE_FORMAT")

    bad_frontend = Metanorma::Compile::Contract.new(
      source: "= T\n", flavor: "generic", frontend: "legacy",
    ).compile
    expect(bad_frontend.diagnostics.map(&:rule_id))
      .to include("CONTRACT_FRONTEND_UNSUPPORTED")

    empty_outputs = Metanorma::Compile::Contract.new(
      source: "= T\n", flavor: "generic", outputs: [],
    ).compile
    expect(empty_outputs.diagnostics.map(&:rule_id))
      .to include("CONTRACT_OUTPUTS_EMPTY")

    no_consent = Metanorma::Compile::Contract.new(
      source: "= T\n", flavor: "generic",
      options: { install_fonts: true, agree_to_terms: false }
    ).compile
    expect(no_consent.diagnostics.map(&:rule_id))
      .to include("CONTRACT_FONTIST_CONSENT")

    unknown = Metanorma::Compile.compile(
      source: "= T\n", type: "no-such-standard", outputs: ["xml"],
    )
    expect(unknown.status).to eq "failed"
    expect(unknown.errors.join).to include("no-such-standard")
    expect(unknown.diagnostics.map(&:rule_id))
      .to include("METANORMA_FLAVOR_UNKNOWN")
    expect(unknown.diagnostics.first.policy).to eq "error"
    expect(unknown.metadata.requested_flavor).to eq "no-such-standard"

    parsed = Metanorma::Compile::Contract.from_hash(
      "source" => "= T\n",
      "flavor" => "generic",
      "outputs" => ["xml"],
      "options" => { "agree_to_terms" => true, "install_fonts" => false },
      "validation" => { "enabled" => false },
      "profile" => true,
    )
    expect(parsed.flavor).to eq "generic"
    expect(parsed.outputs).to eq ["xml"]
    expect(parsed.options.agree_to_terms).to be true
    expect(parsed.options.install_fonts).to be false
    expect(parsed.validation.enabled).to be false
    expect(parsed.profile).to be true
    reparsed = Metanorma::Compile::Contract.from_json(parsed.to_json)
    expect(reparsed.outputs).to eq ["xml"]
    expect(reparsed.options.agree_to_terms).to be true
    expect(reparsed.validation.enabled).to be false
  end

  it "provides a typed default request" do
    contract = Metanorma::Compile::Contract.new(
      document: "document.adoc", flavor: "generic",
    )
    expect(contract.frontend).to eq "model"
    expect(contract.outputs).to eq ["xml"]
    expect(contract.options.agree_to_terms).to be false
    expect(contract.options.install_fonts).to be false
    expect(contract.options.continue_without_fonts).to be true
    expect(contract.validation.enabled).to be true
    expect(contract.profile).to be false

    typed = Metanorma::Compile::Contract.new(
      document: "document.adoc", type: :generic,
    )
    expect(typed.flavor).to eq "generic"
    expect(typed.type).to eq "generic"
  end
end
