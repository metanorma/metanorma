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

  it "names a member's :docx output .docx for a :doc-only processor" do
    name = renderer.send(:output_filename_with_extension, "member.xml",
                         :docx, Metanorma::Standoc::Processor.new)
    expect(name).to eq "member.docx"
  end

  it "registers the .docx path for a member that asks for :docx" do # rubocop:disable RSpec/ExampleLength
    files = instance_double(Metanorma::Collection::FileLookup,
                            preserve_directory_structure?: nil,
                            get: nil)
    renderer.instance_variable_set(:@files, files)
    outputs = {}
    renderer.send(:file_compile_format, "member.xml", "id1", :docx, outputs,
                  processor: Metanorma::Standoc::Processor.new)
    expect(outputs[:docx]).to eq File.join(outdir, "member.docx")
  end

  it "does not fail on a format with no known extension" do
    File.write(File.join(outdir, "member.xyz"), "x")
    expect do
      renderer.send(:preserve_output_dir_structure, "sub/member.xml",
                    "member.xyz", nil, explicit_custom: true)
    end.not_to raise_error
  end
end
