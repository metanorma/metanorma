require_relative "spec_helper"
require "fileutils"
require "fontist"

RSpec.describe Metanorma::Compile do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  # needs to be run before collection_spec.rb for it to work
  it "aborts if include error" do
    require "metanorma-iso"
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      include::common/common-sections/00-abstract.adoc[]

    INPUT
    expect do
      Metanorma::Input::Document.new
        .process(input, "test.adoc", :iso, type: :iso)
    end.to raise_error(SystemExit)
  rescue SystemExit
  end
end
