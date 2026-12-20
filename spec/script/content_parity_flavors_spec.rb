# frozen_string_literal: true

require "spec_helper"
require "yaml"
load File.expand_path("../../script/content_parity.rb", __dir__)

# No-content-loss check (metanorma-document#114): render the sample document
# for each flavor gem present in the bundle with legacy isodoc and with the
# new HTML generator, and compare what the new output loses with the baseline
# in spec/fixtures/content-parity/known_losses.yml. Flavors whose gem is not
# installed are skipped (the script reports them as source-failed).
RETIRED_BASELINE_STATUSES = %w(source-failed legacy-failed).freeze

RSpec.describe "content parity, new HTML vs legacy isodoc" do
  def known_losses
    YAML.safe_load_file(
      File.join(ContentParity::FIXTURE_DIR, "known_losses.yml"),
    )
  end

  # Flavor gems share global state (isodoc classes, i18n), so as in the
  # script's own --all mode each flavor is rendered in a fresh process.
  def run_in_subprocess(flavor, sample)
    script = File.expand_path("../../script/content_parity.rb", __dir__)
    code = <<~RUBY
      load #{script.inspect}; puts JSON.generate(ContentParity.run_case(#{flavor.inspect}, "sample", adoc: #{sample.inspect}))
    RUBY
    out, = Open3.capture2(RbConfig.ruby, "-rbundler/setup", "-e", code)
    JSON.parse(out.lines.last)
  end

  def lost_text(result)
    result["missing_blocks"].map { |block| block["text"] }
  end

  it "loses only the known text blocks for the iso fixture document" do
    xml = File.expand_path("../fixtures/iso/is/document-en.presentation.xml",
                           __dir__)
    script = File.expand_path("../../script/content_parity.rb", __dir__)
    code = <<~RUBY
      load #{script.inspect}; puts JSON.generate(ContentParity.run_case("iso", "fixture", xml: #{xml.inspect}))
    RUBY
    out, = Open3.capture2(RbConfig.ruby, "-rbundler/setup", "-e", code)
    result = JSON.parse(out.lines.last)
    # The legacy isodoc converter is the parity baseline; the iso flavor
    # landed the engine switch, so this baseline retired with it.
    if RETIRED_BASELINE_STATUSES.include?(result["status"]) &&
        result["error"] =~ /uninitialized constant IsoDoc::[\w:]+::HtmlConvert/
      skip "the iso flavor removed its legacy HtmlConvert (engine switch landed)"
    end
    expect(result["status"]).to eq("compared"), result["error"].to_s
    expect(lost_text(result)).to match_array(known_losses.fetch("iso_fixture"))
  end

  %w[iso iec cc generic itu ogc jis plateau].each do |flavor|
    it "loses only the known text blocks for the #{flavor} sample document" do
      sample = File.join(ContentParity::FIXTURE_DIR, "sample.adoc")
      result = run_in_subprocess(flavor, sample)
      gem_name = "metanorma-#{flavor}"
      if result["status"] == "source-failed" &&
          result["error"] == "LoadError: cannot load such file -- #{gem_name}"
        skip "#{gem_name} is not in the bundle"
      end
      # The legacy isodoc converter is the parity suite's baseline; as a
      # flavor lands the engine switch its HtmlConvert is removed and the
      # parity baseline for that flavor retires with it.
      if RETIRED_BASELINE_STATUSES.include?(result["status"]) &&
          result["error"] =~ /uninitialized constant IsoDoc::[\w:]+::HtmlConvert/
        skip "the #{flavor} flavor removed its legacy HtmlConvert (engine switch landed)"
      end
      if flavor == "plateau" && result["status"] == "new-failed"
        pending "the new renderer cannot load Metanorma::Plateau::Document"
      end
      expect(result["status"]).to eq("compared"), result["error"].to_s
      expect(result["missing_headings"]).to be_empty
      expect(lost_text(result)).to match_array(known_losses.fetch(flavor))
    end
  end
end
