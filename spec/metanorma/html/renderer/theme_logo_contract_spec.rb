# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/theme"
require "metanorma/html/concerns/publisher_logos"
require "metanorma/html/concerns/svg_processing"

RSpec.describe "theme logo contract" do
  FIXTURES = File.expand_path("../../fixtures/logo-contract", __dir__)

  def fixture_theme(name)
    Metanorma::Html::Theme.from_theme_dir(File.join(FIXTURES, name))
  end

  # A real host exercising the emission concern without a full renderer.
  class ContractLogoHost
    include Metanorma::Html::Concerns::PublisherLogos
    include Metanorma::Html::Concerns::SvgProcessing

    attr_reader :warnings

    def initialize(theme, publishers:, lang:)
      @theme = theme
      @publishers = publishers
      @lang = lang
      @warnings = []
    end

    def theme
      @theme
    end

    def flavor_publishers(_doc_id)
      @publishers
    end

    def extract_primary_doc_id; end

    def language
      @lang
    end

    def record_render_warning(message)
      @warnings << message
    end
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
      expect(inner.join).to include("wmo-logo-bw.svg")

      cover = host.publisher_logo_spans(slot: "cover", height: 48,
                                        span_class: "cover-logo")
      expect(cover.join).not_to include("bw")
    end

    it "resolves the language-keyed slot for the document language" do
      host = ContractLogoHost.new(fixture_theme("iho-lang"),
                                  publishers: ["IHO"], lang: "es")
      spans = host.publisher_logo_spans(slot: "header", height: 26,
                                        span_class: "brand-logo")
      expect(spans.join).to include("iho-logo_iho-tile-mark-es.svg")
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
      expect(spans.join).to include("tst-logo-bw.svg")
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
    it "rejects the retired logo hash keys" do
      %w[logos_light logos_dark header_logos logo_languages].each do |key|
        yaml = { key => {} }.to_yaml
        expect { Metanorma::Html::Theme.from_yaml(yaml) }
          .to raise_error(ArgumentError, /Unknown theme key/)
      end
    end

    it "requires the record dimensions" do
      yaml = <<~YAML
        logos:
        - publisher: TST
          use: cover
          style: color-light
      YAML
      expect { Metanorma::Html::Theme.from_yaml(yaml) }
        .to raise_error(ArgumentError, /logo record missing file/)
    end

    it "requires the slot dimensions" do
      yaml = <<~YAML
        logo_slots:
        - slot: cover
          use: cover
      YAML
      expect { Metanorma::Html::Theme.from_yaml(yaml) }
        .to raise_error(ArgumentError, /logo slot record missing style/)
    end
  end
end
