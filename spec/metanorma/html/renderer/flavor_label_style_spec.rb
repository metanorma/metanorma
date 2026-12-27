# frozen_string_literal: true

require "spec_helper"
require "kaleidl"
require "tmpdir"

# A flavor declares its LADL label style in the flavor table: a profile
# path, or a resolver taking the document. A flavor whose documents
# number differently (IHO's S-4 Part documents) selects its profile by
# the document, and every output of that document asks the flavor table
# for the same profile.
#
# LADL profiles do not inherit, so a declaration may be a composition —
# { extends: base, overrides: overlay } — where the overlay supersedes
# the base's instances by name and adds its own.
#
# The fixture declares iec, a flavor that prints kaleidl's numbers and
# ships no profile in this bundle: the engine alone finds no profile. The
# declarations supply the bundled ISO profile, in one case with its
# clauses numbered in lower roman through an overlay, so the chosen
# profile shows in the numbers.
RSpec.describe "a flavor's declared label style" do
  let(:fixtures) { File.expand_path("../../../fixtures", __dir__) }
  let(:xml) { File.join(fixtures, "label_parity/invented.presentation.xml") }
  let(:iso_profile) do
    File.expand_path("../../../../data/label_profiles/iso_label_style.lml", __dir__)
  end
  # The overlay supersedes the clause labeller and names a style of its
  # own; every other instance stays the base's.
  let(:roman_overlay) do
    path = File.join(Dir.mktmpdir, "roman_overlay.lml")
    File.write(path, <<~LML)
      instance RomanLabelStyle < LabelStyle {
        name = "Roman Label Style"
        definition {
          The ISO/IEC label style with its clauses numbered in lower roman.
        }
      }

      instance ClauseLabeller < Labeller {
        id = "clause_labeller"
        sequence = RomanLowerNumericSequence
        context = DocumentContext
        type = "clause"
        template = ClauseLabelTemplate
        global_template = ClauseGlobalLabelTemplate
        definition "Labeller for clauses in the main document"
      }
    LML
    path
  end
  let(:roman_profile) do
    source = File.read(iso_profile).sub(
      "instance ClauseLabeller < Labeller {\n" \
      "  id = \"clause_labeller\"\n" \
      "  sequence = DecimalNumericSequence",
      "instance ClauseLabeller < Labeller {\n" \
      "  id = \"clause_labeller\"\n" \
      "  sequence = RomanLowerNumericSequence",
    )
    path = File.join(Dir.mktmpdir, "roman_label_style.lml")
    File.write(path, source)
    path
  end
  let(:document) do
    source = File.read(xml).sub('flavor="standoc"', 'flavor="iec"')
    Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("standoc").from_xml(source)
  end

  def register_iec(label_style)
    registry = Metanorma::Core::FlavorRegistry.new.register(
      Metanorma::Core::Flavor.new(name: :iec,
                                  model_root: "Metanorma::Standoc::Document::Root",
                                  label_style: label_style),
    )
    allow(Metanorma::Core::Flavors).to receive(:table).and_return(registry)
  end

  def renderer
    Metanorma::Html::StandardRenderer.new.tap do |renderer|
      renderer.generate_body(document)
    end
  end

  context "without a declaration" do
    before { register_iec(nil) }

    it "falls back to the flavor's profile on disk, and to no numbering without one" do
      expect(Metanorma::Html::LabelProfile.resolve("iec", document: document)).to be_nil
      expect(renderer.numbering).to be_nil
    end

    it "keeps finding the profile on disk for a flavor that ships one" do
      expect(Metanorma::Html::LabelProfile.resolve("iso", document: document))
        .to eq(iso_profile)
      expect(Metanorma::Html::LabelProfile.path_for("iso")).to eq(iso_profile)
    end
  end

  context "with a profile path" do
    before { register_iec(iso_profile) }

    it "numbers through the declared profile" do
      expect(renderer.numbering).to be_a(Metanorma::Html::Labeller)
      expect(renderer.kaleidl_number("scope")).to eq("1")
    end
  end

  context "with a resolver taking the document" do
    # The document's own profile differs from the flavor's default.
    let(:resolver) do
      default = iso_profile
      chosen = roman_profile
      ->(doc) { doc.nil? ? default : chosen }
    end

    before { register_iec(resolver) }

    it "asks the resolver for the document's profile" do
      expect(Metanorma::Html::LabelProfile.resolve("iec")).to eq(iso_profile)
      expect(Metanorma::Html::LabelProfile.resolve("iec", document: document))
        .to eq(roman_profile)
    end

    it "numbers the document through the profile the resolver picks" do
      renderer = self.renderer
      expect(renderer.numbering).to be_a(Metanorma::Html::Labeller)
      expect(renderer.kaleidl_number("scope")).to eq("i")
      expect(renderer.kaleidl_number("_general")).to eq("ii")
      expect(renderer.kaleidl_number("sub")).to eq("1")
    end
  end

  context "with a composition of a base and an overlay" do
    let(:composition) do
      { extends: iso_profile, overrides: roman_overlay }
    end

    before { register_iec(composition) }

    it "supersedes the base's instances with the overlay's and keeps the rest" do
      composed = Metanorma::Html::LabelProfile
        .load(Metanorma::Html::LabelProfile.resolve("iec", document: document)).to_h
      instances = composed["instances"]
      styles = instances.select { |instance| instance["type"] == "LabelStyle" }
      expect(styles.map { |style| style["properties"]["name"] }).to eq(["Roman Label Style"])
      expect(instances.find { |i| i["name"] == "ClauseLabeller" }
        .dig("properties", "sequence", "ref")).to eq("RomanLowerNumericSequence")
      expect(instances.find { |i| i["name"] == "SubclauseLabeller" }
        .dig("properties", "sequence", "ref")).to eq("DecimalNumericSequence")
      expect(instances.size).to eq(
        Kaleidl.load_profile(iso_profile).to_h["instances"].size,
      )
    end

    it "numbers the document through the composed profile" do
      renderer = self.renderer
      expect(renderer.kaleidl_number("scope")).to eq("i")
      expect(renderer.kaleidl_number("sub")).to eq("1")
    end

    it "has no single profile path" do
      expect(Metanorma::Html::LabelProfile.path_for("iec", document: document))
        .to be_nil
    end
  end
end
