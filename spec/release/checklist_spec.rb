# frozen_string_literal: true

require "yaml"

RSpec.describe "1.19 release checklist" do # rubocop:disable RSpec/DescribeClass
  let(:root) { File.expand_path("../..", __dir__) }
  let(:checklist) do
    File.read(File.join(root, "docs/release/1.19-checklist.adoc"))
  end

  it "is linked from the README" do
    readme = File.read(File.join(root, "README.adoc"))
    expect(readme).to include("docs/release/1.19-checklist.adoc")
  end

  it "names only scripts that exist" do
    scripts = checklist.scan(%r{script/[a-z_]+(?![a-z_.])}).uniq
    expect(scripts.reject { |s| File.exist?(File.join(root, s)) }).to be_empty
  end

  it "names the smoke, full-flow and STS validation scripts" do
    expect(checklist).to include("script/smoke_install",
                                 "script/full_flow_check",
                                 "script/sts_validate")
  end

  it "runs STS validation through leptris, not jing", :aggregate_failures do
    row = checklist[/^\| STS self-validation.*?(?=^\|===)/m]
    expect(row).to include("script/sts_validate", "leptris")
    expect(checklist).not_to match(/\bjing\b/i)
  end

  it "marks the DOCX round-trip gate as awaiting an owner ruling",
     :aggregate_failures do
    row = checklist[/^\| DOCX round-trip.*?(?=^\| STS)/m]
    expect(row).to include("Owner ruling pending", "metanorma#1569")
    expect(row).not_to include("Struck")
  end

  it "has no gate row without a command" do
    expect(checklist).not_to include("No command on `main` yet")
  end

  it "names the release:order rake task" do
    expect(checklist).to include("rake release:order")
  end

  it "passes every launch flavor to the full-flow command" do
    flavors = YAML.safe_load_file(
      File.join(root, "script/full_flow_flavors.yml"),
    ).keys
    command = checklist[%r{^script/full_flow_check.*?^----}m]
    flavors.each { |f| expect(command).to match(/\b#{f}=/) }
  end

  it "does not offer the IALA-vs-IHO spec as the #691 harness command" do
    row = checklist[/\| Harness \(metanorma#691\).*?(?=^\| DOCX)/m]
    expect(row).not_to include("bundle exec rspec")
  end

  describe "struck gates" do
    let(:struck) { checklist[/^=== Struck for 1\.19.*?(?=^Two checks)/m] }
    let(:rows) do
      {
        "c2" => /^\| c2$.*?(?=^\| c3)/m,
        "c3" => /^\| c3$.*?(?=^\| Harness)/m,
        "Harness" => /^\| Harness \(metanorma#691\).*?(?=^\| DOCX)/m,
      }
    end
    let(:reasons) do
      {
        "c2" => /^\* c2: .*metanorma#798/,
        "c3" => /^\* c3: .*metanorma#798/,
        "Harness" => /^\* Harness \(metanorma#691\): .*release-engineering#4/m,
      }
    end

    it "no longer says the c2, c3 and Harness rows have no command" do
      rows.each_value do |pattern|
        expect(checklist[pattern]).not_to include("No command on `main` yet")
      end
    end

    it "gives a reason for each struck gate" do
      reasons.each_value { |reason| expect(struck).to match(reason) }
    end

    it "does not list the pending DOCX gate as struck" do
      expect(struck).not_to include("DOCX")
    end

    it "leaves the STS row alone" do
      expect(checklist).to include("| STS self-validation")
    end
  end

  it "has no unexplained rule reference" do
    expect(checklist).not_to match(/rule 1/i)
  end
end
