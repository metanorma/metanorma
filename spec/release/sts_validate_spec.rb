require "fileutils"
require "stringio"
require "tmpdir"

load File.expand_path("../../script/sts_validate", __dir__)

RSpec.describe StsValidate do
  let(:root) { Dir.mktmpdir("sts-validate") }
  let(:schema) { File.join(root, "NISO-STS-extended-1-mathml3.rng") }
  let(:iso_file) { File.join(root, "iso output", "nested", "iso.sts.xml") }
  let(:oiml_file) { File.join(root, "oiml", "oiml.sts.xml") }

  def valid_xml
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <sts><p>ok</p></sts>
    XML
  end

  def invalid_xml
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <sts><bad/></sts>
    XML
  end

  def schema_rng
    <<~RNG
      <?xml version="1.0" encoding="UTF-8"?>
      <grammar xmlns="http://relaxng.org/ns/structure/1.0">
        <start>
          <element name="sts">
            <oneOrMore><element name="p"><text/></element></oneOrMore>
          </element>
        </start>
      </grammar>
    RNG
  end

  around do |example|
    previous = ENV.fetch("STS_RNG", nil)
    ENV.delete("STS_RNG")
    example.run
  ensure
    if previous
      ENV["STS_RNG"] = previous
    else
      ENV.delete("STS_RNG")
    end
  end

  before do
    FileUtils.mkdir_p([File.dirname(iso_file), File.dirname(oiml_file)])
    File.write(schema, schema_rng)
    File.write(iso_file, valid_xml)
    File.write(oiml_file, valid_xml)
  end

  after { FileUtils.remove_entry(root) }

  def iso_dir
    File.join(root, "iso output")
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
    expect(run_check("--schema", schema, iso_dir, File.dirname(oiml_file)))
      .to eq([true, ["#{iso_file} | PASS |", "#{oiml_file} | PASS |"]])
  end

  it "uses STS_RNG when --schema is omitted" do
    ENV["STS_RNG"] = schema
    expect(run_check(iso_dir)).to eq([true, ["#{iso_file} | PASS |"]])
  end

  it "follows a schema that includes another RNG file" do
    write_including_schema
    expect(run_check("--schema", schema, iso_dir))
      .to eq([true, ["#{iso_file} | PASS |"]])
  end

  it "reports the first validation error and still checks later files",
     :aggregate_failures do
    success, rows = check_with_invalid_iso
    expect(success).to be(false)
    expect(rows).to match([start_with("#{iso_file} | FAIL | "),
                           "#{oiml_file} | PASS |"])
    expect(rows.first).to include("bad")
  end

  def check_with_invalid_iso
    File.write(iso_file, invalid_xml)
    run_check("--schema", schema, iso_dir, File.dirname(oiml_file))
  end

  def write_including_schema
    File.write(File.join(root, "sts-body.rng"), schema_rng)
    File.write(schema, <<~RNG)
      <?xml version="1.0" encoding="UTF-8"?>
      <grammar xmlns="http://relaxng.org/ns/structure/1.0">
        <include href="sts-body.rng"/>
      </grammar>
    RNG
  end

  it "fails when the schema file is missing" do
    File.delete(schema)
    expect(run_check(iso_dir))
      .to eq([false,
              ["#{iso_file} | FAIL | missing schema: set --schema or STS_RNG"]])
  end

  it "fails when the schema does not compile", :aggregate_failures do
    File.write(schema, "<not-a-grammar/>")
    success, rows = run_check("--schema", schema, iso_dir)
    expect(success).to be(false)
    expect(rows.first).to start_with("#{iso_file} | FAIL | schema error: ")
  end

  it "fails an unparseable STS file", :aggregate_failures do
    File.write(iso_file, "")
    success, rows = run_check("--schema", schema, iso_dir)
    expect(success).to be(false)
    expect(rows.first).to eq("#{iso_file} | FAIL | empty input")
  end

  it "fails an empty directory even when another directory passes" do
    File.delete(iso_file)
    rows = ["#{iso_dir} | FAIL | no .sts.xml files found",
            "#{oiml_file} | PASS |"]
    expect(run_check("--schema", schema, iso_dir, File.dirname(oiml_file)))
      .to eq([false, rows])
  end
end
