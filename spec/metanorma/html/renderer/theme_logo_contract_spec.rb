# frozen_string_literal: true

require "spec_helper"
require "metanorma/html"
require "metanorma/html/theme"
require "metanorma/html/concerns/publisher_logos"
require "metanorma/html/concerns/svg_processing"
require "tmpdir"

LOGO_CONTRACT_FIXTURES = File.expand_path("../../../fixtures/logo-contract",
                                          __dir__)

# A real host exercising the emission concern without a full renderer.
class ContractLogoHost
  include Metanorma::Html::Concerns::PublisherLogos
  include Metanorma::Html::Concerns::SvgProcessing

  attr_reader :theme, :lang, :warnings

  def initialize(theme, publishers:, lang:)
    @theme = theme
    @publishers = publishers
    @lang = lang
    @warnings = []
  end

  def flavor_publishers(_doc_id)
    @publishers
  end

  def extract_primary_doc_id; end

  def language
    lang
  end

  def record_render_warning(message)
    warnings << message
  end
end

RSpec.describe "theme logo contract" do
  def fixture_theme(name)
    Metanorma::Html::Theme.from_theme_dir(File.join(LOGO_CONTRACT_FIXTURES, name))
  end

  describe "engine generic theme" do
    it_behaves_like "theme logo contract" do
      let(:theme) { Metanorma::Html::Theme.load(:generic) }
    end
  end

  describe "language-keyed fixture (iho-shaped)" do
    it_behaves_like "theme logo contract" do
      let(:theme) { fixture_theme("iho-lang") }
    end
  end

  describe "style-variety fixture" do
    it_behaves_like "theme logo contract" do
      let(:theme) { fixture_theme("styles") }
    end
  end

  # Taste themes homed in their taste data dirs (metanorma-document#219):
  # the contract validates them exactly like the engine-hosted ones,
  # through the flavor table's branding_dir resolution.
  %w[elf enosema swf].each do |taste|
    describe "#{taste} taste theme (home: metanorma-taste data)" do
      it_behaves_like "theme logo contract" do
        let(:theme) { Metanorma::Html::Theme.load(taste) }
      end
    end
  end

  describe "exact-match language resolution" do
    let(:theme) { fixture_theme("iho-lang") }

    it "resolves the record for the document language" do
      expect(theme.logo_file(publisher: "IHO", use: "cover",
                             style: "color-light", lang: "fr"))
        .to eq("iho-logo_iho-fr.svg")
    end

    it "matches language-independent records for any language" do
      styles = fixture_theme("styles")
      expect(styles.logo_file(publisher: "WMO", use: "cover",
                              style: "color-light", lang: "de"))
        .to eq("wmo-logo-color-light.svg")
    end

    it "misses on an uncovered language without falling back" do
      expect(theme.logo_file(publisher: "IHO", use: "cover",
                             style: "color-light", lang: "de")).to be_nil
    end
  end

  describe "per-slot emission" do
    it "emits every declared style as a tagged span" do
      host = ContractLogoHost.new(fixture_theme("styles"),
                                  publishers: ["WMO"], lang: "en")
      spans = host.publisher_logo_spans(slot: "cover", height: 48,
                                        span_class: "cover-logo")
      expect(spans.join).to include("cover-logo-color-light")
      expect(spans.join).to include("cover-logo-color-dark")
      expect(spans.join).to include("cover-logo-sepia")
    end

    it "draws the bw mark on the inner-cover slot only" do
      host = ContractLogoHost.new(fixture_theme("styles"),
                                  publishers: ["WMO"], lang: "en")
      inner = host.publisher_logo_spans(slot: "inner-cover", height: 48,
                                        span_class: "cover-logo")
      expect(inner.join).to include("cover-logo-bw")

      cover = host.publisher_logo_spans(slot: "cover", height: 48,
                                        span_class: "cover-logo")
      expect(cover.join).not_to include("bw")
    end

    it "resolves the language-keyed slot for the document language" do
      host = ContractLogoHost.new(fixture_theme("iho-lang"),
                                  publishers: ["IHO"], lang: "es")
      spans = host.publisher_logo_spans(slot: "header", height: 26,
                                        span_class: "brand-logo")
      expect(spans.join).to include("IHO tm es")
      expect(spans.join).not_to include("IHO tm fr")
    end

    it "misses an uncovered language with a typed diagnostic" do
      host = ContractLogoHost.new(fixture_theme("iho-lang"),
                                  publishers: ["IHO"], lang: "de")
      spans = host.publisher_logo_spans(slot: "header", height: 26,
                                        span_class: "brand-logo")
      expect(spans).to be_empty
      expect(host.warnings.join).to include("logo miss")
    end

    it "uses the slot's declared fallback and diagnoses the substitution" do
      host = ContractLogoHost.new(fixture_theme("fallback"),
                                  publishers: ["TST"], lang: "en")
      spans = host.publisher_logo_spans(slot: "cover", height: 48,
                                        span_class: "cover-logo")
      expect(spans.join).to include("cover-logo-color-dark")
      expect(spans.join).to include("TST bw")
      expect(host.warnings.join).to include("logo fallback")
    end

    it "skips an undeclared combo with a typed diagnostic" do
      host = ContractLogoHost.new(fixture_theme("fallback"),
                                  publishers: ["TST"], lang: "en")
      spans = host.publisher_logo_spans(slot: "header", height: 26,
                                        span_class: "brand-logo")
      expect(spans).to be_empty
      expect(host.warnings.join).to include("logo miss")
    end
  end

  describe "schema cutover" do
    def theme_from_config(config)
      Dir.mktmpdir do |dir|
        path = File.join(dir, "theme.yaml")
        File.write(path, config.to_yaml)
        Metanorma::Html::Theme.from_file(path)
      end
    end

    it "rejects the retired logo hash keys that have no single meaning" do
      %w[logos_dark header_logos logo_languages].each do |key|
        expect { theme_from_config(key => {}) }
          .to raise_error(ArgumentError, /Unknown theme key/)
      end
    end

    describe "retired logos_light hash" do
      let(:theme) { fixture_theme("legacy-logos-light") }

      before { allow(Metanorma::Html::Theme).to receive(:warn) }

      it_behaves_like "theme logo contract" do
        let(:theme) { fixture_theme("legacy-logos-light") }
      end

      it "says it read the retired key" do
        theme
        expect(Metanorma::Html::Theme).to have_received(:warn)
          .with(/retired logos_light/)
      end

      it "reads each publisher as a cover/color-light record and a cover slot" do
        expect(theme.logo_file(publisher: "TST", use: "cover",
                               style: "color-light")).to eq("tst-logo.svg")
        expect(theme.logo_slots_for("cover").map(&:style))
          .to eq(["color-light"])
      end

      it "refuses to mix the hash with the records" do
        expect do
          theme_from_config("logos_light" => { "TST" => "tst-logo.svg" },
                            "logos" => [])
        end.to raise_error(ArgumentError, /logos_light together with logos/)
      end
    end

    it "requires the record dimensions" do
      expect do
        theme_from_config("logos" => [{ "publisher" => "TST", "use" => "cover",
                                        "style" => "color-light" }])
      end.to raise_error(ArgumentError, /logo record missing file/)
    end

    it "requires the slot dimensions" do
      expect do
        theme_from_config("logo_slots" => [{ "slot" => "cover",
                                             "use" => "cover" }])
      end.to raise_error(ArgumentError, /logo slot record missing style/)
    end
  end

  describe "bipm theme" do
    let(:theme) { Metanorma::Html::Theme.load(:bipm) }

    it "declares the header slot so the header brand draws the BIPM mark" do
      host = ContractLogoHost.new(theme, publishers: ["BIPM"], lang: "en")
      spans = host.publisher_logo_spans(slot: "header", height: 26,
                                        span_class: "brand-logo")
      expect(spans.join).to include("brand-logo-color-light")
      expect(spans.join).to include("<svg")
      expect(host.warnings).to be_empty
    end

    it "drops the root SVG id so repeated slots have unique document ids" do
      host = ContractLogoHost.new(theme, publishers: ["BIPM"], lang: "en")
      svg = host.load_logo_svg("bipm-logo.svg", height: 26)
      expect(svg).to include("<svg")
      expect(svg).not_to match(/<svg[^>]*\sid="/)
    end
  end
end
