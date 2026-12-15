# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "tmpdir"
require "uri"

RSpec.describe Metanorma::Util::FontistHelper, :fontist do
  # Real Fontist behaviour, no stubbing: the manifest names a font that no
  # formula provides, which is the state a blocked download leaves behind.
  let(:missing_font) { "Metanorma Spec Nonexistent Font QWERTZ" }
  let(:processor) { Struct.new(:fonts_manifest).new(nil) }
  let(:source_attributes) { { fonts: missing_font } }

  # Real fontist against a family the suite installs as compile_spec does for
  # the ISO manifest. Fira Code resolves to Bold at 700 and Regular at 400
  # whichever formula fontist's picker takes on a platform or cache (the
  # corpus ships a Google formula with those two files, and the tonsky one
  # beside it), so a declared weight selects among cuts that are there in
  # every install; 800 is a cut no variant of the family ships.
  let(:family) { "Fira Code" }

  def weights_of(manifest)
    manifest[family].transform_values { |entry| entry["weight"] }
  end

  def reset_fontist_state
    Fontist::Config.reset if Fontist::Config.respond_to?(:reset)
    [Fontist::Indexes::FontistIndex, Fontist::Indexes::UserIndex,
     Fontist::Indexes::SystemIndex].each do |index|
      index.instance.reset_cache if index.respond_to?(:instance)
    end
    if defined?(Fontist::SystemIndex) &&
        Fontist::SystemIndex.respond_to?(:reset_cache)
      Fontist::SystemIndex.reset_cache
    end
    Fontist::SystemFont.reset_font_paths_cache if
      Fontist::SystemFont.respond_to?(:reset_font_paths_cache)
    Fontist::SystemFont.reset_find_styles_cache if
      Fontist::SystemFont.respond_to?(:reset_find_styles_cache)
  end

  # A fresh FONTIST_PATH has no system or user index, and building one
  # scans the host's font directories. Seed both with a current, non-empty
  # snapshot so the family lookup reads them without a system scan.
  def seed_sibling_indexes
    { Fontist.user_index_path => "User",
      Fontist.system_index_path => "System" }.each do |path, label|
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, <<~YAML)
        ---
        - path: /nonexistent/#{label}.ttf
          full_name: Metanorma Spec #{label}
          family_name: Metanorma Spec #{label}
          type: Regular
      YAML
      File.write("#{path}.metadata.yml", <<~YAML)
        ---
        last_scan_time: #{Time.now.to_i}
        format_version: 3
      YAML
    end
  end

  before(:all) do
    Fontist::Manifest.from_hash({ "Fira Code" => nil }).install(
      confirmation: "yes", no_progress: true,
    )
  end

  describe ".location_manifest" do
    it "drops the missing font from the manifest, and names the cause" do
      manifest = nil

      expect do
        manifest = described_class.location_manifest(processor,
                                                     source_attributes)
      end.to output(/'#{missing_font}' is not available/).to_stdout

      expect(manifest).not_to include(missing_font)
    end

    it "keeps the error fatal when the caller passes false" do
      expect do
        described_class.location_manifest(
          processor, source_attributes, continue_without_fonts: false
        )
      end.to raise_error(Fontist::Errors::MissingFontError)
    end
  end

  describe ".install_fonts" do
    let(:options) { { install_fonts: true, agree_to_terms: true } }
    let(:cause) do
      "no fontist formula provides it"
    end
    let(:manifest_processor) do
      Struct.new(:fonts_manifest).new({ missing_font => nil })
    end

    it "reports a font it cannot provide without aborting the build" do
      report = /'#{missing_font}' could not be installed \(#{cause}\)/

      expect do
        described_class.install_fonts(manifest_processor, options)
      end.to output(report).to_stdout
    end

    it "names the recorded cause when the render reaches for that font" do
      described_class.install_fonts(manifest_processor, options)

      report = /'#{missing_font}' is not available \(#{cause}\)/

      expect do
        described_class.location_manifest(
          manifest_processor, {}, continue_without_fonts: true
        )
      end.to output(report).to_stdout
    end
  end

  describe "a weights declaration" do
    let(:processor) { Struct.new(:fonts_manifest).new({ family => weights }) }
    let(:options) { { install_fonts: true, agree_to_terms: true } }

    context "naming a cut the family ships" do
      let(:weights) { [700] }

      it "hands over the cuts at that weight, each carrying it" do
        manifest = described_class.location_manifest(processor, {})

        expect(weights_of(manifest)).to eq("Bold" => 700)
      end

      context "when the style groups files that disagree on the weight" do
        # The warm install indexes the variable font beside the static Regular
        # under one style, at 300 and 400: the style must stay for a declared
        # 400 all the same, instead of being dropped for its last file's weight.
        let(:weights) { [400] }

        it "keeps the style whose static sits at the declared weight" do
          manifest = described_class.location_manifest(processor, {})

          expect(weights_of(manifest)).to eq("Regular" => 400)
        end
      end
    end

    context "naming a cut the family lacks" do
      let(:weights) { [800] }

      it "hands over the nearest cut by the CSS rule, and says so" do
        manifest = nil

        expect do
          manifest = described_class.location_manifest(processor, {})
        end.to output(/'Fira Code' has no 800 cut .* uses its 700 cut/).to_stdout

        expect(weights_of(manifest)).to eq("Bold" => 700)
      end
    end

    context "naming a weight the installed static cuts lack" do
      # The family's variable font sits on disk beside its static cuts; 550
      # lies on the weight axis but no static cut carries it. fontist's
      # default install takes the static variant where a family offers both,
      # so the variable font is installed explicitly here.
      let(:weights) { [550] }

      before do
        Fontist::Font.install(family, variable: true, force: true,
                                      confirmation: "yes", no_progress: true)
      end

      it "instantiates the weight from the variable font at its true weight" do
        manifest = described_class.location_manifest(processor, {})
        entries = manifest[family].select do |_, entry|
          entry["weight"] == 550
        end

        expect(entries.size).to eq(1)
        path = entries.values.first["paths"].first
        expect(File.exist?(path)).to be true
        expect(Fontist::FontFile.from_path(path).variable).to be false
        expect(Fontist::Weights.file_weight(path)).to eq(550)
      end
    end

    context "naming several cuts" do
      let(:weights) { [400, 700] }

      it "hands over every cut at those weights" do
        manifest = described_class.location_manifest(processor, {})

        expect(weights_of(manifest)).to eq("Bold" => 700, "Regular" => 400)
      end

      it "installs the family's whole default set" do
        installed = described_class.install_fonts(processor, options)

        expect(installed[family].keys).to include("Regular", "Bold")
      end
    end

    context "absent, the default set" do
      let(:weights) { nil }

      # Fontist weighs the cuts it locates itself (fontist/fontist#591), so
      # the family comes over exactly as located: every style, each with
      # the weight its file carries, and no narrowing.
      it "hands the family over as located, without narrowing" do
        manifest = described_class.location_manifest(processor, {})
        located = Fontist::Manifest.from_hash({ family => nil },
                                              locations: true).to_hash

        expect(manifest).to eq(located)
        expect(manifest[family].keys).to include("Bold", "Regular")
      end
    end

    context "mixing weights and style names" do
      let(:weights) { [400, "Bold"] }
      let(:refusal) { /mixes font weights and style names/ }

      it "is refused before any lookup" do
        expect { described_class.location_manifest(processor, {}) }
          .to raise_error(ArgumentError, refusal)
      end

      # Both legs rescue StandardError for fontist's own failures when the
      # reader asked to continue without fonts (metanorma#788). The grammar is
      # checked before them, so the refusal stays a named error there too
      # instead of becoming a silent render without a font manifest.
      it "is refused on the locate leg with continue_without_fonts on" do
        expect do
          described_class.location_manifest(processor, {},
                                            continue_without_fonts: true)
        end.to raise_error(described_class::ManifestError, refusal)
      end

      it "is refused on the install leg with continue_without_fonts on" do
        expect do
          described_class.install_fonts(
            processor, options.merge(continue_without_fonts: true)
          )
        end.to raise_error(described_class::ManifestError, refusal)
      end
    end

    context "under a fontist that cannot weigh cuts" do
      let(:weights) { [700] }

      before { stub_const("Fontist::VERSION", "3.0.44") }

      # No narrowing and no weight of metanorma's own: the family is handed
      # over exactly as fontist located it, whatever weights fontist reports.
      it "hands the family over as located, without narrowing" do
        manifest = described_class.location_manifest(processor, {})
        located = Fontist::Manifest.from_hash({ family => nil },
                                              locations: true).to_hash

        expect(manifest).to eq(located)
        expect(manifest[family].keys).to include("Bold", "Regular")
      end
    end
  end

  describe "a taste's fonts-manifest" do
    let(:taste) { :widget }

    before do
      allow(Metanorma::TasteRegister).to receive(:fonts_manifest)
        .with(taste).and_return({ family => [700] })
    end

    it "locates the taste's family at the weights it declares" do
      manifest = described_class.location_manifest(processor, {}, taste: taste)

      expect(weights_of(manifest)).to eq("Bold" => 700)
    end

    it "wins over the flavor's entry for a family both declare" do
      both = Struct.new(:fonts_manifest).new({ family => nil })
      manifest = described_class.location_manifest(both, {}, taste: taste)

      expect(weights_of(manifest)).to eq("Bold" => 700)
    end

    it "is read from the taste the compile carries when none is named" do
      manifest = described_class.location_manifest(processor,
                                                   { supplied_type: taste })

      expect(weights_of(manifest)).to eq("Bold" => 700)
    end

    it "counts as custom fonts for a flavor that declares none" do
      custom = described_class.has_custom_fonts?(
        processor, { install_fonts: true }, {}, taste: taste
      )

      expect(custom).to be true
    end

    it "is installed with the document's own fonts" do
      options = { install_fonts: true, agree_to_terms: true,
                  supplied_type: taste }
      installed = described_class.install_fonts(processor, options)

      expect(installed[family].keys).to include("Regular", "Bold")
    end
  end

  describe "a weights declaration on the install leg" do
    let(:processor) { Struct.new(:fonts_manifest).new({ family => [700] }) }
    let(:options) { { install_fonts: true, agree_to_terms: true } }

    def install
      described_class.install_fonts(processor, options)
    end

    def request
      { family => { "weights" => [700] } }
    end

    context "with a fontist that reads a weights request" do
      before do
        response =
          Fontist::Manifest.new([Fontist::ManifestFont.new(name: family)])
        stub_const("Fontist::Manifest::FONT_OPTIONS",
                   Fontist::Manifest::FONT_OPTIONS + ["weights"])
        allow(response).to receive(:install).and_return({})
        allow(Fontist::Manifest).to receive(:from_hash).and_return(response)
        allow(Fontist::Font).to receive(:install)
      end

      it "asks Font.install for the family's cuts at the declared weights" do
        install

        expect(Fontist::Font).to have_received(:install)
          .with(family, weights: [700], confirmation: "yes",
                no_progress: true)
      end

      context "asking for a cut the formula ships as its own family" do
        before do
          allow(Fontist::Font).to receive(:weights_for)
            .and_return([{ weight: 700 }])
        end

        let(:processor) do
          Struct.new(:fonts_manifest).new({ family => [300, 700] })
        end

        it "asks the cut's family for the weight the request did not reach" do
          install

          expect(Fontist::Font).to have_received(:install)
            .with("#{family} Light", confirmation: "yes", no_progress: true)
        end
      end

      context "when the formula names the cut's family differently" do
        before do
          allow(Fontist::Font).to receive(:weights_for).and_return([])
          allow(Fontist::Font).to receive(:install) do |name, **|
            if name.end_with?("SemiBold")
              raise Fontist::Errors::UnsupportedFontError.new(name)
            end
          end
        end

        let(:processor) do
          Struct.new(:fonts_manifest).new({ family => [600] })
        end

        it "tries the next spelling" do
          install

          expect(Fontist::Font).to have_received(:install)
            .with("#{family} Semi Bold", confirmation: "yes", no_progress: true)
        end
      end

      it "hands the same request to the manifest install" do
        install

        expect(Fontist::Manifest).to have_received(:from_hash).with(request)
      end

      it "verifies the same request" do
        install

        expect(Fontist::Manifest).to have_received(:from_hash)
          .with(request, locations: true)
      end
    end

    context "with a fontist that reads no weights request" do
      before do
        # The install leg asks for weights only when the fontist it talks to
        # lists the option; an older fontist's list is simulated by removing it.
        stub_const("Fontist::Manifest::FONT_OPTIONS",
                   Fontist::Manifest::FONT_OPTIONS.grep_v("weights"))
        allow(Fontist::Manifest).to receive(:from_hash).and_call_original
        allow(Fontist::Font).to receive(:install)
      end

      it "asks for the family's default set" do
        install

        expect(Fontist::Manifest).to have_received(:from_hash)
          .with({ family => nil })
        expect(Fontist::Font).not_to have_received(:install)
          .with(anything, hash_including(weights: [700]))
      end
    end
  end

  describe "fontist's installed-font index" do
    def installed_font_entry
      entries = Fontist::Indexes::FontistIndex.instance.fonts
      entries.find { |font| font.family_name == "Fira Code" } || entries.first
    end

    around do |example|
      entry = installed_font_entry
      Dir.mktmpdir("fontist-index") do |dir|
        saved_path = ENV["FONTIST_PATH"]
        ENV["FONTIST_PATH"] = dir
        reset_fontist_state
        seed_sibling_indexes
        begin
          @fontist_dir = dir
          @source_font = entry.path
          @font_family = entry.family_name
          example.run
        ensure
          ENV["FONTIST_PATH"] = saved_path
          reset_fontist_state
        end
      end
    end

    def place_font(directory, filename)
      path = File.join(@fontist_dir, "fonts", directory, filename)
      FileUtils.mkdir_p(File.dirname(path))
      FileUtils.cp(@source_font, path)
      path
    end

    def located_paths
      Array(Fontist::SystemFont.find_styles(@font_family)).map(&:path)
    end

    before do
      FileUtils.mkdir_p(File.join(@fontist_dir,
                                  "versions/v5/formulas/Formulas"))
      @first = place_font("alpha", "alpha.ttf")
      Fontist::Indexes::FontistIndex.instance.rebuild(verbose: false)
      expect(located_paths).to include(@first)
      @second = place_font("beta", "beta.ttf")
      expect(located_paths).not_to include(@second)
    end

    it "sees a font installed in the run after the install leg" do
      processor = Struct.new(:fonts_manifest).new({})
      options = { install_fonts: true, agree_to_terms: true }

      described_class.install_fonts(processor, options)

      expect(located_paths).to include(@second)
    end

    it "rescans on a fontist whose rebuild keeps the recent index" do
      stub_const("Fontist::VERSION", "3.0.11")
      processor = Struct.new(:fonts_manifest).new({})
      options = { install_fonts: true, agree_to_terms: true }

      described_class.install_fonts(processor, options)

      expect(located_paths).to include(@second)
    end
  end

  describe "a family on a fontist without preferred-family matching" do
    def seed_fira_code_cache(real_downloads)
      formula = Fontist::Formula.find_by_key("fira_code")
      return unless formula

      url = formula.resources.flat_map(&:urls).first
      return unless url

      name = File.basename(URI.parse(url).path)
      cached = Dir[File.join(real_downloads, "**", name)].first
      return unless cached

      cache = Fontist::Utils::Cache.new
      relative = File.join("seed", name)
      target = cache.cache_path.join(relative)
      FileUtils.mkdir_p(target.dirname)
      FileUtils.cp(cached, target)
      cache.set(url, relative)
    end

    around do |example|
      saved_path = ENV["FONTIST_PATH"]
      saved_formulas = Fontist.formulas_path
      saved_level = Fontist.ui.level
      formulas_path = saved_formulas.to_s
      downloads_path = Fontist.downloads_path.to_s
      dir = Dir.mktmpdir("fontist-routing")
      begin
        ENV["FONTIST_PATH"] = dir
        Fontist.log_level = :info
        reset_fontist_state
        FileUtils.mkdir_p(File.join(dir, "versions/v5/formulas/Formulas"))
        Fontist.formulas_path = Pathname.new(formulas_path)
        seed_sibling_indexes
        begin
          seed_fira_code_cache(downloads_path)
          example.run
        ensure
          Fontist.log_level = saved_level
          Fontist.formulas_path = saved_formulas
          ENV["FONTIST_PATH"] = saved_path
          reset_fontist_state
        end
      ensure
        begin
          FileUtils.remove_entry(dir)
        rescue SystemCallError
          # Windows can hold a downloaded font file open past the example.
          nil
        end
      end
    end

    before { stub_const("Fontist::VERSION", "3.0.11") }

    let(:processor) do
      Struct.new(:fonts_manifest).new({ "Fira Code" => nil })
    end
    let(:options) { { install_fonts: true, agree_to_terms: true } }

    it "installs the static formula and resolves the family" do
      expect do
        described_class.install_fonts(processor, options)
      end.to output(/Installing from formula "fira_code"/).to_stdout

      manifest = described_class.location_manifest(
        processor, {}, continue_without_fonts: false
      )
      expect(manifest).to include("Fira Code")

      paths = Array(Fontist::SystemFont.find_styles("Fira Code"))
        .map(&:path)
      expect(paths.any? { |path| path.include?("fira_code") }).to be true
    end

    it "treats a missing weights option list as an old fontist" do
      hide_const("Fontist::Manifest::FONT_OPTIONS")
      weighted = Struct.new(:fonts_manifest).new({ "Fira Code" => [700] })

      expect do
        described_class.install_fonts(weighted, options)
      end.to output(/Installing from formula "fira_code"/).to_stdout

      manifest = described_class.location_manifest(
        weighted, {}, continue_without_fonts: false
      )
      expect(manifest).to include("Fira Code")
    end
  end
end

RSpec.describe Metanorma::Util::FontistHelper do
  describe ".append_source_fonts" do
    def append(manifest, fonts)
      described_class.append_source_fonts(manifest.dup, { fonts: fonts })
    end

    it "names a family for its default set" do
      expect(append({}, "STIX Two Math")).to eq("STIX Two Math" => nil)
    end

    it "strips the separators' whitespace from each name" do
      expect(append({}, " D050000L ; TeXGyreTermes "))
        .to eq("D050000L" => nil, "TeXGyreTermes" => nil)
    end

    it "lets an entry ask for cuts by their weights" do
      expect(append({}, "Source Sans 3[600,800]"))
        .to eq("Source Sans 3" => [600, 800])
    end

    it "adds an entry's weights to what the flavor and the taste declare" do
      expect(append({ "Source Sans 3" => [400, 700] }, "Source Sans 3[600,800]"))
        .to eq("Source Sans 3" => [400, 600, 700, 800])
    end

    it "leaves the flavor's declaration when the entry names no weights" do
      expect(append({ "Source Sans 3" => [400, 700] }, "Source Sans 3"))
        .to eq("Source Sans 3" => [400, 700])
    end

    it "reads a cut list with either spacing and ignores an empty entry" do
      expect(append({}, "A[ 300 , 400 ];;B"))
        .to eq("A" => [300, 400], "B" => nil)
    end

    it "leaves a malformed bracket to the manifest's own validation" do
      expect(append({}, "A[abc]")).to eq("A[abc]" => nil)
    end
  end
end
