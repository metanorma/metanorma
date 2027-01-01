# frozen_string_literal: true

require "spec_helper"

# Site-model chrome labels (contents heading, skip link, "on this page",
# not-found title) resolve from the site profile's declared labels, then
# the shared document i18n table for the page language, keeping the
# English fallback.
RSpec.describe Metanorma::Document::SiteModel::StaticSerializer do
  let(:site_model_class) { Metanorma::Document::SiteModel }
  let(:bundle_class) { Metanorma::Document::SiteBundle }

  def build_model(language:, route_locale: nil, labels: nil)
    site_profile = if labels
                     Metanorma::Document::Collection::SiteProfile.new(
                       labels: Metanorma::Document::Collection::SiteProfile::Labels.new(labels),
                     )
                   end
    site_model_class.new(
      metadata: site_model_class::Metadata.new(title: "Site",
                                               language: language),
      site_profile: site_profile,
      navigation: [
        bundle_class::NavigationTree.new(
          id: "primary", title: "Primary",
          entries: [bundle_class::NavigationEntry.new(title: "Doc",
                                                      route: "/doc.html")],
        ),
      ],
      routes: [
        site_model_class::Route.new(
          path: "/doc.html", file_path: "doc.html", title: "Doc",
          entry_ids: ["e1"], locale: route_locale
        ),
      ],
      view_entries: [
        site_model_class::ViewEntry.new(
          id: "e1", route: "/doc.html", title: "Doc",
          node_type: "document",
          content: site_model_class::Content.new(
            html: "<p>Body</p>",
            headings: [
              site_model_class::Heading.new(id: "h1", text: "Section",
                                            level: 2),
            ],
          ),
        ),
      ],
    )
  end

  def page_html(model, path: "doc.html")
    result = described_class.new(model).emit
    expect(result.valid?).to be(true)
    result.files.find { |file| file.path == path }.content
  end

  describe "an English site" do
    let(:html) { page_html(build_model(language: "en")) }

    it "keeps the English chrome defaults" do
      expect(html).to include('<html lang="en"')
      expect(html).to include("class=\"site-nav-summary\">Contents</summary>")
      expect(html).to include("href=\"#main-content\">Skip to main content</a>")
      expect(html).to include("class=\"otp-title\">On this page</p>")
      expect(html).to include("aria-label=\"On this page\"")
    end
  end

  describe "a zh-Hans site" do
    let(:model) { build_model(language: "zh-Hans") }
    let(:html) { page_html(model) }

    it "renders the site-model labels from the zh-Hans i18n table" do
      expect(html).to include('<html lang="zh-Hans"')
      expect(html).to include("class=\"site-nav-summary\">目次</summary>")
      expect(html).to include("href=\"#main-content\">跳至主要内容</a>")
      expect(html).to include("class=\"otp-title\">本页内容</p>")
      expect(html).to include("aria-label=\"本页内容\"")
    end

    it "renders the not-found title from the zh-Hans table" do
      not_found = page_html(model, path: "404.html")
      expect(not_found).to include("<title>页面未找到</title>")
      expect(not_found).to include(">页面未找到</h1>")
    end
  end

  describe "a route carrying its own locale" do
    let(:html) do
      page_html(build_model(language: "en", route_locale: "zh-Hans"))
    end

    it "uses the route language for the page chrome" do
      expect(html).to include('<html lang="zh-Hans"')
      expect(html).to include("class=\"site-nav-summary\">目次</summary>")
    end
  end

  describe "a site profile with its own labels" do
    let(:html) do
      page_html(build_model(language: "zh-Hans",
                            labels: { contents: "自定义目录" }))
    end

    it "uses the site profile label ahead of the i18n table" do
      expect(html).to include("class=\"site-nav-summary\">自定义目录</summary>")
      expect(html).to include("href=\"#main-content\">跳至主要内容</a>")
    end
  end
end
