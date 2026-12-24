require "spec_helper"
require "tmpdir"

# Word output is .docx since the legacy .doc converter was deleted
# (metanorma/metanorma#1545). A collection member with an explicit output
# filename in a subdirectory gets its .docx moved there, as its .doc was.
RSpec.describe Metanorma::Collection::Renderer do
  let(:outdir) { Dir.mktmpdir }
  let(:renderer) do
    described_class.allocate.tap do |r|
      r.instance_variable_set(:@outdir, outdir)
    end
  end

  after { FileUtils.rm_rf(outdir) }

  def move(ext)
    File.write(File.join(outdir, "member.#{ext}"), "PK")
    renderer.send(:preserve_output_dir_structure, "sub/member.xml",
                  "member.#{ext}", ext, explicit_custom: true)
  end

  %w(docx doc).each do |ext|
    it "moves .#{ext} output into the explicit output subdirectory" do
      expect(move(ext)).to eq "sub/member.#{ext}"
    end
  end

  it "leaves no .docx in the output root after the move" do
    move("docx")
    expect(File.exist?(File.join(outdir, "member.docx"))).to be false
  end

  it "puts the .docx file in the subdirectory" do
    move("docx")
    expect(File.exist?(File.join(outdir, "sub", "member.docx"))).to be true
  end
end
