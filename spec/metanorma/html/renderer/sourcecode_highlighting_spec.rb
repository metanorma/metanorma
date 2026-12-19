# frozen_string_literal: true

require "moxml"
require "spec_helper"
require "metanorma/html/generator"

# The document HTML renderer highlights sourcecode through Semalume:
# token spans carry the theme (sl-*) classes and the page carries the
# scoped theme stylesheet.
RSpec.describe "HTML renderer sourcecode Semalume highlighting" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:html) do
    Metanorma::Html::Generator.generate(
      Metanorma::Iso::Document::Root.from_xml(File.read(path)),
    )
  end
  let(:page) { Moxml.new.parse_html(html) }
  let(:figure) do
    page.root.xpath("//figure").find do |f|
      f["class"].to_s.split.include?("sourcecode")
    end
  end
  let(:pre) { figure.xpath(".//pre").first }

  it "highlights the listing with Semalume token spans" do
    classes = pre.xpath(".//span").map { |s| s["class"].to_s }
    expect(classes).to include("sl-entity-name-builtin")
    expect(classes.any? { |c| c.start_with?("sl-string") }).to be true
    expect(classes.select { |c| c.match?(/\A(nb|s2|k)\z/) }).to be_empty
  end

  it "preserves source line breaks" do
    expect(pre.text.lines.size).to eq(4)
    expect(pre.text).to include(%(puts "Hello, world."\n))
  end

  it "includes the scoped Semalume theme CSS in the page" do
    expect(html).to include(
      "figure.sourcecode pre .sl-entity-name-tag{color:#7ee787}",
    )
    expect(html).not_to include(".sourcecode pre .nb")
  end
end
