# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
require_relative "../../../support/site_pipeline_spec_helper"
require "tmpdir"
require "yaml"

RSpec.describe "static site/theme profiles" do
  let(:collection) { Metanorma::Document::Collection }
  let(:fixture_dir) do
    File.expand_path(
      "../../../fixtures/collection/site_profile", __dir__
    )
  end
  let(:site_path) { File.join(fixture_dir, "site.yaml") }
  let(:theme_path) { File.join(fixture_dir, "theme.yaml") }

  def site_reference(**overrides)
    options = { "file" => "site.yaml" }
    collection::ProfileReference.new(
      name: "example-site", kind: "site", version: "1",
      source: "local", options: options, **overrides
    )
  end

  def pdfa_profile_dir
    candidates = []
    if ENV["PDFA_TASTE_DATA_DIR"]
      candidates << ENV["PDFA_TASTE_DATA_DIR"]
    end
    repo_root = File.expand_path("../../../..", __dir__)
    candidates << File.expand_path(
      "../mn-taste-pdfa-site/data/pdfa", repo_root
    )
    candidates.find do |dir|
      File.file?(File.join(dir, "site.yaml"))
    end
  end

  describe Metanorma::Document::Collection::ProfileLoader do
    it "loads the typed site profile from YAML and JSON" do
      result = described_class.load_file(site_path, kind: "site")
      expect(result).to be_valid
      expect(result.error_codes).to be_empty
      expect(result.format).to eq("yaml")
      profile = result.profile
      expect(profile).to be_a(collection::SiteProfile)
      expect(profile.id).to eq("example")
      expect(profile.title).to eq("Example Site")
      expect(profile.description).to eq("Example description.")
      expect([profile.brand.name, profile.brand.home_label])
        .to eq(["Example Org", "Example Home"])
      expect(profile.brand.logo.file).to eq("assets/example-logo.svg")
      expect(profile.brand.logo.alt).to eq("Example logo")
      expect(profile.palette.primary).to eq("#112233")
      expect(profile.typography.font_body).to eq("Example Sans")
      expect(profile.labels.skip_to_content).to eq("Jump to content")
      expect(profile.route_defaults.start_route).to eq("index.html")
      expect(profile.metadata.site_name).to eq("Example Site Name")
      expect(profile.metadata.social.twitter_card).to eq("summary")
      expect(profile.search.minimum_query_length).to eq(2)
      expect(profile.theme.stylesheet).to eq("example-theme.css")
      expect(profile.theme.modes).to eq(%w[light dark])
      expect(profile.accessibility.minimum_contrast_ratio).to eq(4.5)
      expect(profile.page_profiles.document).to eq("theme.yaml")
      expect(profile.component_profiles.cover)
        .to eq("templates/cover.html.liquid")
      expect(profile.source_dir).to eq(File.expand_path(fixture_dir))
      expect(profile.checksum).to match(/\A[0-9a-f]{64}\z/)

      roundtrip = described_class.load(
        profile.to_json, kind: :site, format: :json, path: "site.json"
      )
      expect(roundtrip).to be_valid
      expect(roundtrip.profile.brand.name).to eq("Example Org")
      expect(roundtrip.profile.palette.accent).to eq("#445566")
      expect(roundtrip.profile.labels.not_found).to eq("Missing page")
    end

    it "loads the typed theme profile" do
      result = described_class.load_file(theme_path, kind: "theme")
      expect(result).to be_valid
      theme = result.profile
      expect(theme).to be_a(collection::ThemeProfile)
      expect(theme.primary).to eq("#112233")
      expect(theme.font_mono).to eq("Example Mono")
      expect(theme.publishers).to eq(["Example Publisher"])
      expect(theme.logos.first.file).to eq("assets/example-logo.svg")
      expect(theme.logo_slots.first.slot).to eq("cover")
      expect(theme.extends).to eq("example-base")
    end

    it "reports missing, unsupported and malformed profile files" do
      missing = described_class.load_file(
        File.join(fixture_dir, "nope.yaml"), kind: "site"
      )
      expect(missing).not_to be_valid
      expect(missing.error_codes).to include("profile_not_found")

      unsupported = described_class.load_file(
        File.join(fixture_dir, "site.txt"), kind: "site"
      )
      expect(unsupported.error_codes).to include("unsupported_profile_format")

      malformed = described_class.load("palette: [\n", kind: "site",
                                                       path: "bad.yaml")
      expect(malformed).not_to be_valid
      expect(malformed.error_codes).to include("invalid_profile")
    end

    it "rejects non-data profiles and unknown keys" do
      Dir.mktmpdir("profile-data") do |dir|
        script_path = File.join(dir, "script.yaml")
        File.write(script_path, "id: bad\nscripts:\n  build: true\n")
        script = described_class.load_file(script_path, kind: "site")
        expect(script).not_to be_valid
        expect(script.error_codes).to include("non_data_profile")

        nav_path = File.join(dir, "nav.yaml")
        File.write(nav_path, "id: bad\nnavigation:\n  - home\n")
        nav = described_class.load_file(nav_path, kind: "site")
        expect(nav.error_codes).to include("non_data_profile")

        tag_path = File.join(dir, "tag.yaml")
        File.write(tag_path, "id: !ruby/object:Object {}\n")
        tagged = described_class.load_file(tag_path, kind: "site")
        expect(tagged.error_codes).to include("invalid_profile")

        unknown_path = File.join(dir, "unknown.yaml")
        File.write(unknown_path, "id: bad\nbogus_key: value\n")
        unknown = described_class.load_file(unknown_path, kind: "site")
        expect(unknown.error_codes).to include("unknown_profile_key")

        alias_path = File.join(dir, "alias.yaml")
        File.write(
          alias_path,
          "id: bad\npalette: &p\n  primary: '#fff'\nmetadata: *p\n",
        )
        aliased = described_class.load_file(alias_path, kind: "site")
        expect(aliased).not_to be_valid
      end
    end

    it "reports invalid palette, route and theme values" do
      bad = collection::SiteProfile.from_yaml(<<~YAML)
        id: bad
        palette:
          primary: '#112233; } body { color: red'
        route_defaults:
          html_extension: bogus
        theme:
          default_mode: Dark Mode
          modes:
            - 'dark;'
      YAML
      bad.source_dir = fixture_dir
      diagnostics = bad.validate
      expect(diagnostics.map(&:code)).to all(eq("invalid_profile_value"))
      expect(diagnostics.map(&:subject)).to include(
        "palette.primary", "route_defaults.html_extension",
        "theme.default_mode", "theme.modes[0]"
      )
    end
  end

  describe Metanorma::Document::Collection::ProfileResolver do
    it "resolves a local site profile and its theme profile and assets" do
      resolver = described_class.new(
        profiles: [site_reference], root: fixture_dir,
      )
      resolution = resolver.resolve(site_reference)

      expect(resolution).to be_valid
      expect(resolution.error_codes).to be_empty
      expect(resolution.warnings).to be_empty
      expect(resolution.kind).to eq("site")
      expect(resolution.site_profile.id).to eq("example")
      expect(resolution.theme_profile).not_to be_nil
      expect(resolution.theme_profile.primary).to eq("#112233")
      expect(resolution.path).to eq(site_path)
      expect(resolution.checksum).to match(/\A[0-9a-f]{64}\z/)
      expect(resolution.assets.map(&:reference)).to contain_exactly(
        "assets/example-logo.svg", "example-theme.css"
      )
      logo = resolution.assets.find do |asset|
        asset.reference == "assets/example-logo.svg"
      end
      expect(logo.role).to eq("logo")
      expect(logo.media_type).to eq("image/svg+xml")
      expect(logo.content).to include("<svg")
      stylesheet = resolution.assets.find do |asset|
        asset.reference == "example-theme.css"
      end
      expect(stylesheet.role).to eq("stylesheet")
      expect(stylesheet.media_type).to eq("text/css")
    end

    it "resolves a metanorma-taste profile source by taste and file" do
      reference = collection::ProfileReference.new(
        name: "example-taste-site", kind: "site",
        source: "metanorma-taste",
        options: { "taste" => "example", "file" => "site.yaml" }
      )
      resolver = described_class.new(
        profiles: [reference],
        taste_directories: { "example" => fixture_dir },
      )
      resolution = resolver.resolve(reference)

      expect(resolution).to be_valid
      expect(resolution.site_profile.id).to eq("example")
      expect(resolution.assets.map(&:reference))
        .to include("assets/example-logo.svg")

      default_file = collection::ProfileReference.new(
        name: "example-taste-default", kind: "site",
        source: "metanorma-taste",
        options: { "taste" => "example" }
      )
      default_resolution = resolver.resolve(default_file)
      expect(default_resolution).to be_valid
      expect(default_resolution.site_profile.id).to eq("example")
    end

    it "resolves an explicit theme profile reference" do
      reference = collection::ProfileReference.new(
        name: "example-theme", kind: "theme", source: "local",
        options: { "file" => "theme.yaml" }
      )
      resolution = described_class.new(
        profiles: [reference], root: fixture_dir,
      ).resolve(reference)

      expect(resolution).to be_valid
      expect(resolution.site_profile).to be_nil
      expect(resolution.theme_profile.primary).to eq("#112233")
      expect(resolution.assets.map(&:reference))
        .to include("assets/example-logo.svg")
    end

    it "leaves reference-only profiles without a source unresolved" do
      reference = collection::ProfileReference.new(
        name: "reference-only", kind: "site", version: "1",
      )
      resolution = described_class.new(
        profiles: [reference], root: fixture_dir,
      ).resolve(reference)

      expect(resolution).to be_valid
      expect(resolution.profile).to be_nil
      expect(resolution.diagnostics).to be_empty
    end

    it "reports missing, unsafe and invalid profile sources" do
      resolver = described_class.new(root: fixture_dir)
      missing = resolver.resolve(site_reference(
                                   options: { "file" => "nope.yaml" },
                                 ))
      expect(missing.error_codes).to include("profile_not_found")

      unsafe = resolver.resolve(site_reference(
                                  options: { "file" => "../outside.yaml" },
                                ))
      expect(unsafe.error_codes).to include("unsafe_profile_path")

      remote = resolver.resolve(collection::ProfileReference.new(
                                  name: "remote", kind: "site",
                                  source: "https://example.test/site.yaml"
                                ))
      expect(remote.error_codes).to include("unsupported_profile_source")

      no_taste = resolver.resolve(collection::ProfileReference.new(
                                    name: "no-taste", kind: "site", source: "metanorma-taste",
                                    options: { "file" => "site.yaml" }
                                  ))
      expect(no_taste.error_codes).to include("invalid_profile_source")

      missing_taste = resolver.resolve(collection::ProfileReference.new(
                                         name: "missing-taste", kind: "site", source: "metanorma-taste",
                                         options: { "taste" => "missing-taste", "file" => "site.yaml" }
                                       ))
      expect(missing_taste.error_codes)
        .to include("profile_source_not_found")

      unsafe_taste = resolver.resolve(collection::ProfileReference.new(
                                        name: "unsafe-taste", kind: "site", source: "metanorma-taste",
                                        options: { "taste" => "example", "file" => "../site.yaml" }
                                      ))
      expect(unsafe_taste.error_codes).to include("unsafe_profile_path")
    end

    it "reports invalid profile data and missing asset references" do
      Dir.mktmpdir("profile-resolver") do |dir|
        bad_path = File.join(dir, "bad.yaml")
        File.write(bad_path, "id: bad\nscripts:\n  build: true\n")
        resolver = described_class.new(root: dir)
        bad = resolver.resolve(site_reference(
                                 options: { "file" => "bad.yaml" },
                               ))
        expect(bad).not_to be_valid
        expect(bad.error_codes).to include("non_data_profile")

        minimal_path = File.join(dir, "site.yaml")
        File.write(minimal_path, <<~YAML)
          id: minimal
          brand:
            name: Minimal
            logo:
              file: assets/missing-logo.svg
        YAML
        missing_ref = resolver.resolve(site_reference)
        expect(missing_ref).to be_valid
        expect(missing_ref.warnings.map(&:code))
          .to include("missing_profile_reference")
        expect(missing_ref.assets).to be_empty
      end
    end

    it "resolves a local pdf profile stylesheet and validates it" do
      Dir.mktmpdir("pdf-profile") do |dir|
        xsl_path = File.join(dir, "print.xsl")
        File.write(xsl_path, <<~XSL)
          <?xml version="1.0"?>
          <xsl:stylesheet version="1.0"
            xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
            <xsl:template match="/"/>
          </xsl:stylesheet>
        XSL
        reference = collection::ProfileReference.new(
          name: "print-pdf", kind: "pdf", version: "1",
          source: "local", options: { "file" => "print.xsl" }
        )
        resolver = described_class.new(profiles: [reference], root: dir)
        resolution = resolver.resolve(reference)

        expect(resolution).to be_valid
        expect(resolution.error_codes).to be_empty
        expect(resolution.kind).to eq("pdf")
        expect(resolution.site_profile).to be_nil
        expect(resolution.theme_profile).to be_nil
        expect(resolution.pdf_profile).not_to be_nil
        expect(resolution.profile).to equal(resolution.pdf_profile)
        profile = resolution.pdf_profile
        expect(profile.name).to eq("print-pdf")
        expect(profile.kind).to eq("pdf")
        expect(profile.source).to eq("local")
        expect(profile.path).to eq(xsl_path)
        expect(profile.media_type).to eq("application/xslt+xml")
        expect(profile.size).to eq(File.size(xsl_path))
        expect(profile.checksum).to match(/\A[0-9a-f]{64}\z/)
        expect(resolution.checksum).to eq(profile.checksum)

        invalid_path = File.join(dir, "not-stylesheet.xsl")
        File.write(invalid_path, "<html><body>not xslt</body></html>")
        invalid = resolver.resolve(collection::ProfileReference.new(
                                     name: "bad-pdf", kind: "pdf", source: "local",
                                     options: { "file" => "not-stylesheet.xsl" }
                                   ))
        expect(invalid).not_to be_valid
        expect(invalid.error_codes).to include("invalid_profile")
        expect(invalid.pdf_profile).to be_nil

        missing = resolver.resolve(collection::ProfileReference.new(
                                     name: "missing-pdf", kind: "pdf", source: "local",
                                     options: { "file" => "nope.xsl" }
                                   ))
        expect(missing).not_to be_valid
        expect(missing.error_codes).to include("profile_not_found")

        reference_only = resolver.resolve(collection::ProfileReference.new(
                                            name: "reference-only-pdf", kind: "pdf", version: "1",
                                          ))
        expect(reference_only).to be_valid
        expect(reference_only.kind).to eq("pdf")
        expect(reference_only.profile).to be_nil
        expect(reference_only.diagnostics).to be_empty
      end
    end

    it "resolves a pdf profile from a metanorma-taste default file" do
      Dir.mktmpdir("pdf-taste") do |dir|
        File.write(File.join(dir, "pdf.xsl"), <<~XSL)
          <xsl:transform version="1.0"
            xmlns:xsl="http://www.w3.org/1999/XSL/Transform"/>
        XSL
        reference = collection::ProfileReference.new(
          name: "taste-pdf", kind: "pdf", source: "metanorma-taste",
          options: { "taste" => "example" }
        )
        resolver = described_class.new(
          profiles: [reference],
          taste_directories: { "example" => dir },
        )
        resolution = resolver.resolve(reference)

        expect(resolution).to be_valid
        expect(resolution.kind).to eq("pdf")
        expect(resolution.pdf_profile.path).to eq(File.join(dir, "pdf.xsl"))

        prefixed = resolver.resolve(collection::ProfileReference.new(
                                      name: "taste-pdf-prefixed", kind: "pdf",
                                      source: "metanorma-taste",
                                      options: { "taste" => "example",
                                                 "file" => "data/example/pdf.xsl" }
                                    ))
        expect(prefixed).to be_valid
        expect(prefixed.pdf_profile.path)
          .to eq(File.join(dir, "pdf.xsl"))
      end
    end

    it "validates the PDFA site profile data when present" do
      dir = pdfa_profile_dir
      skip "PDFA profile data is not available" if dir.nil?

      result = collection::ProfileLoader.load_file(
        File.join(dir, "site.yaml"), kind: "site"
      )
      expect(result).to be_valid
      expect(result.error_codes).to be_empty
      profile = result.profile
      theme = YAML.safe_load_file(
        File.join(dir, "theme.yaml"), aliases: false
      )
      expect([profile.id, profile.title])
        .to eq(["pdfa", "PDF Association Documents"])
      expect([profile.brand.name, profile.brand.logo.file])
        .to eq(["PDF Association", "assets/pdfa-logo.svg"])
      %w[
        primary accent accent_deep primary_light accent_light warm warm_light
        gradient
      ].each do |name|
        expect(profile.palette.public_send(name)).to eq(theme[name])
      end
      %w[font_body font_sans font_mono font_url].each do |name|
        expect(profile.typography.public_send(name)).to eq(theme[name])
      end
      expect(profile.labels.contents).to eq("Contents")
      expect(profile.route_defaults.start_route).to eq("index.html")
      expect(profile.metadata.keywords).to include("PDF")
      expect(profile.theme.modes).to eq(%w[light sepia dark oled])
      expect(profile.accessibility.minimum_contrast_ratio).to eq(4.5)

      reference = collection::ProfileReference.new(
        name: "pdfa-site", kind: "site", source: "metanorma-taste",
        options: { "taste" => "pdfa", "file" => "site.yaml" }
      )
      resolution = described_class.new(
        profiles: [reference],
        taste_directories: { "pdfa" => dir },
      ).resolve(reference)
      expect(resolution).to be_valid
      expect(resolution.error_codes).to be_empty
      expect(resolution.warnings).to be_empty
      expect(resolution.site_profile.id).to eq("pdfa")
      expect(resolution.theme_profile).not_to be_nil
      expect(resolution.assets.map(&:reference)).to include(
        "assets/pdfa-logo.svg", "htmlstylesheet-override.css"
      )
    end
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
