# frozen_string_literal: true

require "spec_helper"
require "rake"
require "metanorma/parity/html_content"

RSpec.describe Rake::Task do
  let(:failed_exit) do
    an_instance_of(SystemExit).and(have_attributes(status: 1))
  end

  let(:link_diff_output) do
    <<~OUTPUT
      sample.presentation.xml: differences (-isodoc +document)
        xrefs:
          -1 ["See clause", "1 Scope"]
          +1 ["See clause", "2 Terms"]
    OUTPUT
  end

  around do |example|
    Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
  end

  def run_parity(path)
    Rake.with_application do
      load File.expand_path("../../lib/tasks/parity.rake", __dir__)
      described_class["parity:html"].invoke("standoc", path)
    end
  end

  it "aborts parity:html with a short message for a missing path" do
    expect { run_parity("missing") }
      .to output("No such file or directory: missing\n").to_stderr
      .and raise_error(failed_exit)
  end

  def comparison_result(diff)
    File.write("sample.presentation.xml", "<metanorma/>")
    comparer = instance_double(Metanorma::Parity::HtmlContent)
    allow(Metanorma::Parity::HtmlContent).to receive(:new)
      .with(:standoc).and_return(comparer)
    allow(comparer).to receive(:compare).with("sample.presentation.xml")
      .and_return(diff)
  end

  it "reports parity and succeeds for an empty content diff" do
    comparison_result({})
    expect { run_parity("sample.presentation.xml") }
      .to output("sample.presentation.xml: parity\n").to_stdout
  end

  it "reports resolved link differences and exits unsuccessfully" do
    comparison_result(xrefs: [[["See clause", "1 Scope"]],
                              [["See clause", "2 Terms"]]])
    expect { run_parity("sample.presentation.xml") }
      .to output(link_diff_output).to_stdout
      .and raise_error(failed_exit)
  end

  def compile_minimal(source)
    File.write("minimal.adoc", source)
    Metanorma::Compile.new.compile(
      "minimal.adoc", type: :standoc, extension_keys: [:presentation]
    )
  end

  it "reports parity for a minimal document rendered by both real engines" do
    compile_minimal("= Minimal\n\n== Scope\n\nOne paragraph.\n")
    expect { run_parity("minimal.presentation.xml") }
      .to output("minimal.presentation.xml: parity\n").to_stdout
  end

  context "with two clauses and document metadata" do
    let(:source) do
      <<~ADOC
        = Minimal
        :docnumber: 1
        :revdate: 2026-12-17

        == Scope

        One paragraph.

        == Details

        Another paragraph.
      ADOC
    end

    it "reports parity" do
      compile_minimal(source)
      expect { run_parity("minimal.presentation.xml") }
        .to output("minimal.presentation.xml: parity\n").to_stdout
    end
  end
end
