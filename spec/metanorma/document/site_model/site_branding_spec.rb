# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Site profile branding" do
  let(:site_model) { Metanorma::Document::SiteModel }
  let(:bundle) { Metanorma::Document::SiteBundle }
  let(:profile_model) { Metanorma::Document::Collection::SiteProfile }

  let(:iho_profile) do
    profile_model.new(
      schema_version: 1,
      id: "iho",
      title: "IHO S-4",
      tagline: "Regulations for International (INT) Charts",
      description: "IHO S-4 collection site",
      language: "en",
      direction: "ltr",
      brand: profile_model::Brand.new(
        name: "International Hydrographic Organization",
        publisher: "International Hydrographic Organization",
        url: "https://iho.int",
        home_label: "IHO S-4",
        logo: profile_model::Logo.new(file: "iho-logo.svg", alt: "IHO logo"),
      ),
      palette: profile_model::Palette.new(
        primary: "#05164D",
        accent: "#00AAA9",
        accent_deep: "#008887",
        primary_light: "#eaf5f5",
        accent_light: "#e0f7f6",
        warm: "#FEDC5B",
        warm_light: "#fff9e6",
        gradient: "linear-gradient(135deg, #03103a 0%, #05164D 50%, #00AAA9 100%)",
      ),
      typography: profile_model::Typography.new(
        font_body: "Source Serif 4",
        font_sans: "Source Sans 3",
        font_mono: "Source Code Pro",
        font_url: "https://fonts.googleapis.com/css2?family=Source+Sans+3",
      ),
      labels: profile_model::Labels.new(
        on_this_page: "Clauses",
        previous: "Back",
        next: "Forward",
        documents: "S-4 contents",
        search: "Find",
      ),
      search: profile_model::Search.new(
        enabled: true,
        placeholder: "Search S-4…",
        minimum_query_length: 2,
      ),
      theme: profile_model::ThemeSettings.new(
        name: "iho",
        default_mode: "light",
        modes: %w[light dark sepia oled],
      ),
      accessibility: profile_model::Accessibility.new(
        standard: "WCAG 2.2 AA",
        skip_link: true,
        landmarks: true,
        focus_visible: true,
        reduced_motion: true,
        minimum_contrast_ratio: 4.5,
      ),
    )
  end

  let(:section_html) do
    <<~HTML
      <div class="title-section">
        <p class="cover-doc-id">S-4 Part A</p>
        <div class="cover-title"><span class="subtitle">Section 100 - General</span></div>
        <div class="coverpage-tc-name"><span>hssc</span></div>
      </div>
      <div class="main-section"><div id="_toc"><h1>Contents</h1></div>
      <p class="doc-title"><span class="title-text">Section 100 - General</span></p>
      <div id="A-101"><h1><span class="caption-label">1</span><span class="caption-delim">  </span>A-101 Purpose of International Charts</h1>
      <p>The aim of the international chart concept.</p></div>
      <div id="B-201"><h2>B-201 Chart Specifications</h2>
      <div id="B-201-1"><h3>B-201.1 Details</h3></div></div>
      </div>
    HTML
  end

  let(:model) do
    first = site_model::Route.new(
      path: "/part-a-en.html",
      file_path: "part-a-en.html",
      title: "Part A",
      kind: "part",
      entry_ids: ["part-a-en"],
      data_chunk: "data/part-a-en.json",
    )
    second = site_model::Route.new(
      path: "/part-a-section-100-en.html",
      file_path: "part-a-section-100-en.html",
      title: "Section 100 - General",
      kind: "section",
      entry_ids: ["part-a-section-100-en"],
      data_chunk: "data/part-a-section-100-en.json",
    )
    entries = [
      site_model::ViewEntry.new(
        id: "part-a-en",
        route: "/part-a-en.html",
        title: "Part A",
        node_type: "part",
        numbering: "1.1",
        anchor: "part-a-en",
        edition: "4.10.0",
      ),
      site_model::ViewEntry.new(
        id: "part-a-section-100-en",
        route: "/part-a-section-100-en.html",
        title: "Section 100 - General",
        node_type: "section",
        numbering: "1.1.1",
        anchor: "part-a-section-100-en",
        edition: "4.10.0",
        breadcrumb: [
          site_model::Breadcrumb.new(
            id: "part-a-en", kind: "part", title: "Part A",
            route: "/part-a-en.html",
          ),
          site_model::Breadcrumb.new(
            id: "part-a-section-100-en", kind: "section",
            title: "Section 100 - General",
            route: "/part-a-section-100-en.html",
          ),
        ],
        content: site_model::Content.new(
          media_type: "text/html",
          html: section_html,
          headings: [],
        ),
      ),
    ]
    navigation = bundle::NavigationTree.new(
      id: "site-pages",
      title: "IHO S-4",
      entries: [
        bundle::NavigationEntry.new(
          label: "IHO S-4",
          title: "IHO S-4",
          route: "/part-a-en.html",
          kind: "publication",
          children: [
            bundle::NavigationEntry.new(
              label: "Part A",
              title: "Part A",
              route: "/part-a-en.html",
              kind: "part",
              doctype: "specification",
              status: "in-force",
              edition: "4.10.0",
              children: [
                bundle::NavigationEntry.new(
                  label: "Section 100 - General",
                  title: "Section 100 - General",
                  route: "/part-a-section-100-en.html",
                  kind: "section",
                  doctype: "specification",
                  status: "in-force",
                  edition: "4.10.0",
                  children: [],
                ),
              ],
            ),
          ],
        ),
      ],
    )
    site_model.new(
      schema_version: site_model::SCHEMA_VERSION,
      contract_version: site_model::CONTRACT_VERSION,
      metadata: site_model::Metadata.new(
        title: "IHO S-4",
        site_name: "IHO S-4",
        description: "IHO S-4 collection site",
        language: "en",
        direction: "ltr",
        start_route: "/part-a-en.html",
      ),
      routes: [first, second],
      view_entries: entries,
      navigation: [navigation],
      site_profile: iho_profile,
      profile_assets: [
        site_model::ProfileAsset.new(
          path: "assets/profile/iho-logo.svg",
          source_ref: "iho-logo.svg",
          role: "logo",
          media_type: "image/svg+xml",
          content: "<svg xmlns=\"http://www.w3.org/2000/svg\"/>",
          checksum: "a" * 64,
          size: 48,
        ),
      ],
    )
  end

  describe Metanorma::Document::SiteModel::RenderHelpers do
    it "derives brand tokens and per-mode variables from the palette" do
      css = described_class.profile_stylesheet(iho_profile, nil)
      expect(css).to include("--site-brand-primary: #05164D;")
      expect(css).to include("--site-brand-accent: #00AAA9;")
      expect(css).to include("--site-warm: #FEDC5B;")
      expect(css).to include('"Source Serif 4", system-ui, sans-serif')
      expect(css).to include(':root[data-theme="light"]')
      expect(css).to include(':root[data-theme="dark"]')
      expect(css).to include(':root[data-theme="sepia"]')
      expect(css).to include(':root[data-theme="oled"]')
      # Light mode: navy top bar, white text, light sidebar.
      expect(css).to include("--site-topbar-bg: #05164D;")
      expect(css).to include("--site-topbar-text: #ffffff;")
      expect(css).to include("--site-sidebar-bg: #eaf5f5;")
      expect(css).to include("--site-accent-soft: #e0f7f6;")
      # OLED: black canvas.
      expect(css).to include("--site-bg: #000000;")
    end

    it "returns an empty stylesheet without a profile or tokens" do
      expect(described_class.profile_stylesheet(nil, nil)).to eq("")
    end

    it "extracts clause headings from Metanorma HTML, skipping cover and contents" do
      headings = described_class.headings_from_html(section_html)
      expect(headings.map(&:id)).to eq(%w[A-101 B-201 B-201-1])
      expect(headings.map(&:level)).to eq([2, 3, 4])
      expect(headings.map(&:text)).to eq(
        ["1 A-101 Purpose of International Charts",
         "B-201 Chart Specifications", "B-201.1 Details"],
      )
    end

    it "ignores title h1 headings outside a main section" do
      html = "<h1>2 Details</h1><h2 id=\"assembly\">2.1 Assembly</h2>" \
             "<p>Body.</p><h3 id=\"steps\">Steps</h3>"
      headings = described_class.headings_from_html(html)
      expect(headings.map(&:id)).to eq(%w[assembly steps])
      expect(headings.map(&:level)).to eq([2, 3])
    end

    it "returns no headings for content without headings" do
      expect(described_class.headings_from_html("<p>Only text.</p>")).to eq([])
    end
  end

  describe "StaticSerializer branding" do
    let(:result) { site_model::StaticSerializer.new(model).emit }
    let(:files) { result.files.each_with_object({}) { |f, h| h[f.path] = f.content } }

    it "compacts the non-routable edition tier out of the navigation" do
      edition = bundle::NavigationEntry.new(
        label: "Regulations of the IHO for International (INT) Charts",
        title: "Regulations of the IHO for International (INT) Charts",
        kind: "edition",
        edition: "4.10.0",
        children: [
          bundle::NavigationEntry.new(
            label: "Part A", route: "/part-a-en.html", kind: "part",
            children: []
          ),
        ],
      )
      tree = bundle::NavigationTree.new(
        id: "site-pages",
        entries: [
          bundle::NavigationEntry.new(
            label: "IHO S-4", route: "/part-a-en.html", kind: "publication",
            children: [edition]
          ),
        ],
      )
      compacted_model = site_model.new(
        metadata: model.metadata,
        routes: model.routes,
        view_entries: model.view_entries,
        navigation: [tree],
      )
      rendered = site_model::StaticSerializer.new(compacted_model).emit
      page = rendered.files.find { |f| f.path == "part-a-en.html" }.content
      expect(page).to include("Part A")
      expect(page).not_to include('data-kind="edition"')
      expect(page).to include("v4.10.0")
    end

    it "emits the branded header, cover typography and derived contents" do
      expect(result.valid?).to be(true), result.diagnostics.map(&:message).join("\n")
      page = files["part-a-section-100-en.html"]
      expect(page).to include('data-site-profile="iho"')
      expect(page).to include("International Hydrographic Organization")
      expect(page).to include("Regulations for International (INT) Charts")
      expect(page).to include('class="site-logo"')
      expect(page).to include("/assets/profile/iho-logo.svg")
      expect(page).to include('alt="IHO logo"')
      expect(page).to include("S-4 contents")
      expect(page).to include('<meta name="theme-color" content="#05164D">')
      expect(page).to include("https://fonts.googleapis.com/css2?family=Source+Sans+3")

      # Derived in-document contents rail (no content.headings recorded).
      expect(page).to include('<p class="otp-title">Clauses</p>')
      expect(page).to include('href="#A-101"')
      expect(page).to include('href="#B-201"')
      expect(page).to include('otp-level-4')
      expect(page).not_to include('href="#_toc"')

      # Entry chips from the matched navigation entry.
      expect(page).to include("entry-chip-doctype")
      expect(page).to include("Specification")
      expect(page).to include("In Force")
      expect(page).to include("Edition 4.10.0")

      # Profile labels drive prev/next.
      expect(page).to include("Back")
      expect(files["part-a-en.html"]).to include("Forward")
    end

    it "emits the profile variables in the shared stylesheet" do
      css = files["assets/site.css"]
      expect(css).to include("--site-brand-primary: #05164D;")
      expect(css).to include(':root[data-theme="dark"]')
      expect(css).to include("--site-topbar-bg: #05164D;")
      # The SPA runtime stylesheet (shared design tokens) is prepended.
      expect(css).to include("--site-topbar-height")
      expect(css).to include("--reader-font-scale")
      expect(css).to include(".entry-content .title-section")
    end
  end

  describe "SpaSerializer branding" do
    let(:result) { site_model::SpaSerializer.new(model).emit }
    let(:files) { result.files.each_with_object({}) { |f, h| h[f.path] = f.content } }

    it "inlines the profile variables in the shell for first paint" do
      expect(result.valid?).to be(true), result.diagnostics.map(&:message).join("\n")
      shell = files["index.html"]
      expect(shell).to include('<style data-metanorma-profile="site-profile">')
      expect(shell).to include("--site-brand-primary: #05164D;")
      expect(shell).to include('--site-topbar-bg: #05164D;')
      expect(shell).to include('<meta name="theme-color" content="#05164D">')
      expect(shell).to include("https://fonts.googleapis.com/css2?family=Source+Sans+3")
      expect(shell).to include("assets/theme.css")
      expect(shell).to include('href="#main-content">Skip')
      bundle_json = JSON.parse(files["site-bundle.json"])
      expect(bundle_json["site_profile"]["brand"]["logo"]["file"]).to eq("iho-logo.svg")
      expect(bundle_json["site_profile"]["palette"]["primary"]).to eq("#05164D")
    end

    it "writes the profile variables into assets/theme.css" do
      css = files["assets/theme.css"]
      expect(css).to include("--site-brand-primary: #05164D;")
      expect(css).to include(':root[data-theme="oled"]')
    end
  end
end
