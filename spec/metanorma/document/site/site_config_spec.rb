# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

RSpec.describe Metanorma::Document::Site::SiteConfig do
  it "loads the typed site configuration with its nested records" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "site.yaml")
      File.write(path, <<~YAML)
        title: PDF Association Documents
        description: Publications
        theme: pdfa
        brand:
          name: PDF Association
          logo: assets/pdfa-logo.svg
        nav:
          - label: Home
            href: index.html
        hero:
          eyebrow: PDF Association
          title: PDF Association publications
          subtitle: Specifications and guides
        sponsors:
          - name: Adobe
            url: https://www.adobe.com
        documents_heading: Documents
      YAML
      config = described_class.from_file(path)
      expect(config.title).to eq("PDF Association Documents")
      expect(config.theme).to eq("pdfa")
      expect(config.brand.name).to eq("PDF Association")
      expect(config.brand.logo).to eq("assets/pdfa-logo.svg")
      expect(config.brand.href).to eq("index.html")
      expect(config.nav.map { |n| [n.label, n.href] }).to eq([["Home", "index.html"]])
      expect(config.hero.title).to eq("PDF Association publications")
      expect(config.sponsors.map { |s| [s.name, s.url] }).to eq([["Adobe", "https://www.adobe.com"]])
      expect(config.documents_heading).to eq("Documents")
    end
  end
end
