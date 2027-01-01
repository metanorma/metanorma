# frozen_string_literal: true

require_relative "../../spec_helper"
require "tmpdir"

RSpec.describe "Metanorma::Compile#diagnostics" do
  let(:compiler) { Metanorma::Compile.new }
  let(:dir) { Dir.mktmpdir }

  around { |example| Dir.chdir(dir) { example.run } }

  after { FileUtils.rm_rf(dir) }

  def compile_doc
    input = File.join(dir, "gate.adoc")
    File.write(input, <<~ADOC)
      = X
      A
      :docnumber: 1
      :no-isobib:

      [[X]]
      == Clause 1

      See <<UNDEFINED_REF>>.
    ADOC
    begin
      compiler.compile(input, type: :generic, extension_keys: [:xml],
                              no_install_fonts: true)
    rescue SystemExit
      # the build gate fails on the error-policy xref diagnostic
    end
  end

  it "is empty before a compile" do
    expect(compiler.diagnostics).to eq []
    expect(compiler.diagnostics).to be_frozen
  end

  it "exposes the validation findings as Precono::Diagnostic records" do
    compile_doc
    diagnostics = compiler.diagnostics
    expect(diagnostics).to all(be_a(Precono::Diagnostic))
    xref = diagnostics.find { |d| d.code == "STANDOC_38" }
    expect(xref).to have_attributes(
      severity: "error",
      source: "metanorma",
      message: a_string_including("UNDEFINED_REF"),
    )
  end

  it "returns frozen, Ractor-shareable diagnostics" do
    compile_doc
    expect(compiler.diagnostics).to be_frozen
    expect(Ractor.shareable?(compiler.diagnostics)).to be(true)
    expect(compiler.diagnostics).to all(be_frozen)
  end

  it "keeps the existing validation report output working" do
    compile_doc
    report = Metanorma::Diagnostic::Report.from_json(
      File.read(File.join(dir, "gate.diagnostics.json")),
    )
    expect(report.diagnostics.map(&:rule_id)).to include("STANDOC_38")
  end

  it "validates against the metanorma Precono profile" do
    compile_doc
    registry = Precono::Registry.new([Metanorma.precono_profile])
    compiler.diagnostics.each do |diagnostic|
      expect(registry.validate("diagnostic", diagnostic.to_h)).to be_empty
    end
  end
end
