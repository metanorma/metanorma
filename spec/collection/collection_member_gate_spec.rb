# frozen_string_literal: true

require_relative "../spec_helper"

# The build gate (metanorma/metanorma#1822) inside a collection: members
# compile on a thread pool, whose workers swallow any non-StandardError.
# A member whose compile the gate stops must be reported as that member's
# failure and fail the collection build, not silently drop out of it.
RSpec.describe Metanorma::Collection do # rubocop:disable RSpec/SpecFilePathFormat
  let(:outdir) { File.join(FileUtils.pwd, "spec/fixtures/output_gate") }
  let(:gate_stop) do
    SystemExit.new(1, "FATAL ERRORS:\n\nAnchor NOWHERE is undefined")
  end

  before do
    allow_any_instance_of(Metanorma::Compile) # rubocop:disable RSpec/AnyInstance
      .to receive(:gate!).and_raise(gate_stop)
  end

  after { FileUtils.rm_rf(outdir) }

  def render_collection
    described_class.parse("spec/fixtures/collection/collection.dup.yml")
      .render(format: %i[presentation xml], output_folder: outdir,
              compile: { install_fonts: false })
  end

  def render_collection_past_failure
    render_collection
  rescue Metanorma::RenderFailureException
    nil
  end

  it "fails the build when the gate stops a member's compile" do
    expect { render_collection }
      .to raise_error(Metanorma::RenderFailureException,
                      /Failed to render collection member .*Anchor NOWHERE/m)
  end

  it "writes the member's outputs before the gate stops the build" do
    render_collection_past_failure
    expect(File).to exist(File.join(outdir, "dummy.xml"))
  end
end
