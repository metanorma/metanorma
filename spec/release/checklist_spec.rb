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

  it "names the smoke and full-flow scripts" do
    expect(checklist).to include("script/smoke_install",
                                 "script/full_flow_check")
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

  it "has no unexplained rule reference" do
    expect(checklist).not_to match(/rule 1/i)
  end
end
