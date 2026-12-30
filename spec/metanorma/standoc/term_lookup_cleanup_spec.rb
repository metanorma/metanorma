require "spec_helper"
require "timeout"

RSpec.describe Metanorma::Standoc::TermLookupCleanup do
  let(:doc) do
    Moxml.new(:leptris).parse(<<~XML)
      <metanorma>
        <terms>
          <term>
            <preferred><expression><name>eps</name></expression></preferred>
            <domain>One</domain>
          </term>
          <term>
            <preferred><expression><name>eps</name></expression></preferred>
            <domain>Two</domain>
          </term>
        </terms>
        <clause><p><concept><refterm>eps</refterm></concept></p></clause>
      </metanorma>
    XML
  end
  let(:clause) { doc.at("//clause") }
  let(:log) do
    Metanorma::Utils::Log.new(
      Metanorma::Standoc::Converter::STANDOC_LOG_MESSAGES,
    )
  end

  it "does not loop when .. returns the same node outside a term" do
    # Stop the old parent hop on a root-to-root loop; the fix walks ancestors.
    allow(clause).to receive(:at).with("..").and_return(clause)

    Timeout.timeout(5) { described_class.new(doc, log).call }

    expect(doc.at("//concept/errormsg").text).to include("not resolved")
  end

  it "records the ambiguous mention outside a term as unresolved" do
    described_class.new(doc, log).call

    expect(log.diagnostics.map(&:message).join).to include("eps")
  end
end
