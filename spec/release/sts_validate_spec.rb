require "fileutils"
require "stringio"
require "tmpdir"

load File.expand_path("../../script/sts_validate", __dir__)

RSpec.describe StsValidate do
  let(:root) { Dir.mktmpdir("sts-validate") }
  let(:schema) { File.join(root, "schema.rng") }
  let(:jing) { File.join(root, "jing") }
  let(:iso_file) { File.join(root, "iso output", "nested", "iso.sts.xml") }
  let(:oiml_file) { File.join(root, "oiml", "oiml.sts.xml") }

  before do
    allow(ENV).to receive(:fetch).with("STS_RNG", nil).and_return(schema)
    allow(ENV).to receive(:fetch).with("JING", "jing").and_return(jing)
    FileUtils.mkdir_p([File.dirname(iso_file), File.dirname(oiml_file)])
    FileUtils.touch([schema, iso_file, oiml_file])
  end

  after { FileUtils.remove_entry(root) }

  def iso_dir
    File.join(root, "iso output")
  end

  def stub_jing(file, success, log = "")
    status = instance_double(Process::Status, success?: success)
    allow(Open3).to receive(:capture2e)
      .with(jing, File.expand_path(schema), File.expand_path(file))
      .and_return([log, status])
  end

  def run_check(*args)
    original_stdout = $stdout
    $stdout = StringIO.new
    success = described_class.run?(args)
    [success, $stdout.string.lines.drop(1).map(&:strip)]
  ensure
    $stdout = original_stdout
  end

  it "validates nested ISO and OIML output using the explicit schema" do
    allow(ENV).to receive(:fetch).with("STS_RNG", nil).and_return(nil)
    stub_jing(iso_file, true)
    stub_jing(oiml_file, true)
    expect(run_check("--schema", schema, iso_dir, File.dirname(oiml_file)))
      .to eq([true, ["#{iso_file} | PASS |", "#{oiml_file} | PASS |"]])
  end

  it "reports the first validation error and still checks later files" do
    log = "warning: setup\n1:2: error: bad XML\nerror: another error\n"
    stub_jing(iso_file, false, log)
    stub_jing(oiml_file, true)
    rows = ["#{iso_file} | FAIL | 1:2: error: bad XML", "#{oiml_file} | PASS |"]
    expect(run_check(iso_dir, File.dirname(oiml_file))).to eq([false, rows])
  end

  it "fails when jing cannot be launched" do
    expect(run_check(iso_dir))
      .to eq([false, ["#{iso_file} | FAIL | jing not found: #{jing}"]])
  end

  it "fails when the schema file is missing" do
    File.delete(schema)
    expect(run_check(iso_dir))
      .to eq([false,
              ["#{iso_file} | FAIL | missing schema: set --schema or STS_RNG"]])
  end

  it "fails an empty directory even when another directory passes" do
    File.delete(iso_file)
    stub_jing(oiml_file, true)
    rows = ["#{iso_dir} | FAIL | no .sts.xml files found",
            "#{oiml_file} | PASS |"]
    expect(run_check(iso_dir, File.dirname(oiml_file))).to eq([false, rows])
  end
end
