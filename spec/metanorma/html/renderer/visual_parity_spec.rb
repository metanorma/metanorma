# frozen_string_literal: true

require "spec_helper"
require "json"
require "open3"
require "tmpdir"

RSpec.describe "Bundled IEC HTML body visual parity" do
  before do
    skip "Set HTML_THEME_PARITY=1 after installing frontend Puppeteer/Chromium" unless ENV["HTML_THEME_PARITY"] == "1"

    # Loaded here, not at file load, so the flavour converters never alter
    # global state for the other (always-run) HTML specs.
    require "isodoc/iec/html_convert"
    require "isodoc/iec/presentation_xml_convert"
  end

  let(:fixture) { File.expand_path("../../../fixtures/html-theme-parity/document.xml", __dir__) }
  let(:browser_script) { File.expand_path("../../../support/html_theme_parity.mjs", __dir__) }
  let(:properties) do
    %w[font-family font-size font-weight font-style line-height color
       background-color margin-top margin-bottom padding-top padding-bottom letter-spacing]
  end
  let(:probes) do
    {
      "foreword" => "#parity-foreword > :is(h1,h2)",
      "scope" => "#parity-scope > :is(h1,h2)",
      "subclause" => "#parity-subclause > :is(h1,h2,h3)",
      "paragraph" => "#parity-paragraph",
      "detail" => "#parity-detail",
    }.map { |name, selector| { name: name, legacy: selector, theme: selector } }
  end
  let(:variants) { %w[plain default] }

  def compare(directory, legacy, theme, selected = probes, styles = properties)
    input = { pages: { legacy: legacy, theme: theme }, probes: selected, properties: styles }
    input_path = File.join(directory, "comparison.json")
    File.write(input_path, JSON.generate(input))
    stdout, stderr, status = Open3.capture3("node", browser_script, input_path)
    raise "Browser comparison failed (#{status.exitstatus}): #{stderr}" unless status.success?

    JSON.parse(stdout)
  end

  # Renders in a subprocess, isolated from spec-side theme registration.
  # "default" is the theme the IEC renderer picks itself; "plain" is that
  # theme without its extra_css.
  def render(variant, path)
    script = <<~RUBY
      require "metanorma/document"
      require "metanorma/iec/document"
      require "metanorma/iec/html"
      document = Metanorma::Iec::Document::Root.from_xml(File.read(ARGV.fetch(0)))
      options = {}
      if ARGV.fetch(1) == "plain"
        theme = Metanorma::Html::Theme.load(:iec).dup
        theme.extra_css = nil
        options[:theme] = theme
      end
      print Metanorma::Iec::Html::Renderer.new.generate_full_document(document, **options)
    RUBY
    lib = File.expand_path("../../../../lib", __dir__)
    html, error, status = Open3.capture3(RbConfig.ruby, "-I", lib, "-e", script, fixture, variant)
    expect(status).to be_success, error
    File.write(path, html)
  end

  it "matches legacy structure and computed key styles by default" do
    Dir.mktmpdir("iec-theme-parity") do |directory|
      legacy = File.join(directory, "legacy.html")
      theme = File.join(directory, "theme.html")
      IsoDoc::Iec::HtmlConvert.new({})
        .convert(File.join(directory, "sample.xml"), File.read(fixture), false, legacy)
      render("default", theme)
      result = compare(directory, legacy, theme)
      if ENV["HTML_THEME_PARITY_OUTPUT"]
        output = ENV.fetch("HTML_THEME_PARITY_OUTPUT")
        FileUtils.mkdir_p(output)
        FileUtils.cp([legacy, theme], output)
        File.write(File.join(output, "comparison.json"), JSON.pretty_generate(result))
      end
      expect(result.fetch("mismatches")).to be_empty,
                                            result.fetch("mismatches").join("\n")
    end
  end

  it "leaves the cover styles unchanged" do
    Dir.mktmpdir("iec-cover") do |directory|
      plain = File.join(directory, "plain.html")
      theme = File.join(directory, "theme.html")
      render("plain", plain)
      render("default", theme)
      cover = %w[.title-section .cover-grid .cover-meta .cover-body]
        .map { |selector| { name: selector, legacy: selector, theme: selector } }
      result = compare(directory, plain, theme, cover)
      expect(result.fetch("mismatches")).to be_empty,
                                            result.fetch("mismatches").join("\n")
    end
  end

  %w[dark sepia oled].each do |reader_theme|
    it "keeps the #{reader_theme} reader theme's text colours" do
      Dir.mktmpdir("iec-#{reader_theme}") do |directory|
        pages = variants.map do |variant|
          path = File.join(directory, "#{variant}.html")
          render(variant, path)
          html = File.read(path)
          File.write(path, html.sub("<html", %(<html data-theme="#{reader_theme}")))
          path
        end
        result = compare(directory, *pages, probes, %w[color background-color])
        expect(result.fetch("mismatches")).to be_empty,
                                              result.fetch("mismatches").join("\n")
      end
    end
  end

  it "detects changed text and computed styles" do
    Dir.mktmpdir("changed-theme-parity") do |directory|
      legacy = File.join(directory, "legacy.html")
      theme = File.join(directory, "theme.html")
      html = '<!doctype html><html><body><p id="parity-paragraph">Original</p></body></html>'
      File.write(legacy, html)
      File.write(theme, html.sub("Original", "Changed").sub("<p ", '<p style="font-size: 20px" '))
      result = compare(directory, legacy, theme)
      differences = result.fetch("mismatches").join("\n")
      expect(differences).to include("paragraph.text:", "paragraph.font-size:")
    end
  end

  it "rejects missing probes rather than passing empty output" do
    Dir.mktmpdir("empty-theme-parity") do |directory|
      file = File.join(directory, "empty.html")
      File.write(file, "<!doctype html><html><body></body></html>")
      result = compare(directory, file, file)
      expect(result.fetch("mismatches").size).to eq(probes.size)
      expect(result.fetch("mismatches").join).to include("expected one element per renderer")
    end
  end
end
