# frozen_string_literal: true

require_relative "../spec_helper"

# The build gate (metanorma/metanorma#1822) inside a collection: members
# compile on a thread pool, whose workers swallow any non-StandardError.
# A member whose compile the gate stops must be reported as that member's
# failure and fail the collection build, not silently drop out of it.
RSpec.describe Metanorma::Collection do
  let(:outdir) { File.join(FileUtils.pwd, "spec/fixtures/output_gate") }

  after { FileUtils.rm_rf(outdir) }

  it "fails the build when the gate stops a member's compile" do
    allow_any_instance_of(Metanorma::Compile) # rubocop:disable RSpec/AnyInstance
      .to receive(:gate!)
      .and_raise(SystemExit.new(1, "FATAL ERRORS:\n\nAnchor NOWHERE " \
                                   "is undefined"))
    expect do
      described_class.parse("spec/fixtures/collection/collection.dup.yml")
        .render(format: %i[presentation xml], output_folder: outdir,
                compile: { install_fonts: false })
    end.to raise_error(Metanorma::RenderFailureException,
                       /Failed to render collection member .*Anchor NOWHERE/m)
    # the gate stops the build after the member's outputs are written
    expect(File.exist?(File.join(outdir, "dummy.xml"))).to be true
  end
end
