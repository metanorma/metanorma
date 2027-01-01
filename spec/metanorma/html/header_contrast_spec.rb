# frozen_string_literal: true

require "spec_helper"
require "metanorma/html"

RSpec.describe "HTML renderer header and muted text" do
  # The themes this gem ships; flavor gems register further ones.
  def shipped_themes
    Dir.children(Metanorma::Html::Theme::THEMES_DIR)
      .map { |entry| entry.delete_suffix(".yaml") }
  end

  def styles(theme_name)
    root = Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">Doc</title><language>en</language></bibdata>
        <sections><clause id="c"><title>C</title><p>Text</p></clause></sections>
      </metanorma>
    XML
    html = Metanorma::Html::StandardRenderer.new.generate_full_document(
      root, theme: Metanorma::Html::Theme.load(theme_name)
    )
    html[%r{<style>(.*?)</style>}m, 1].gsub(%r{/\*.*?\*/}m, "")
  end

  # Declarations of every rule written for exactly this selector, in order.
  def declarations(css, selector)
    css.scan(/^[ \t]*#{Regexp.escape(selector)}\s*\{([^{}]*)\}/)
      .flat_map { |(body)| body.scan(/([\w-]+)\s*:\s*([^;]+)/) }
      .to_h { |name, value| [name, value.strip] }
  end

  def token(css, name, mode)
    themed = declarations(css, ":root[data-theme=\"#{mode}\"]")[name]
    themed || declarations(css, ":root")[name]
  end

  def luminance(hex)
    hex = hex.delete_prefix("#")
    hex = hex.chars.map { |c| c * 2 }.join if hex.size == 3
    r, g, b = hex.scan(/../).map do |pair|
      v = pair.to_i(16) / 255.0
      v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055)**2.4
    end
    (0.2126 * r) + (0.7152 * g) + (0.0722 * b)
  end

  def contrast(one, other)
    low, high = [luminance(one), luminance(other)].sort
    (high + 0.05) / (low + 0.05)
  end

  it "wraps a long document number and lets the shown header grow with it" do
    css = styles("iso")

    expect(declarations(css, ".header-doc-id")).to include(
      "white-space" => "normal", "overflow-wrap" => "anywhere",
      "flex-shrink" => "1", "min-width" => "0"
    )
    expect(declarations(css, ".doc-header:not(.header-hidden)"))
      .to include("min-height" => "max-content")
  end

  it "keeps muted text at 4.5:1 in every theme and reader mode" do
    low = shipped_themes.flat_map do |name|
      css = styles(name)
      %w[light dark sepia oled].product(
        %w[--color-bg --color-bg-light --color-sidebar-bg],
      ).filter_map do |mode, background|
        ratio = contrast(token(css, "--color-text-muted", mode),
                         token(css, background, mode))
        "#{name} #{mode} #{background} #{ratio.round(2)}" if ratio < 4.5
      end
    end

    expect(low).to eq([])
  end

  it "does not fade the muted text or header text below its token colour" do
    css = styles("iso")
    faded = [".toc-list-count", ".header-doc-id", ".header-doc-title",
             ".header-doc-title.visible", ".reading-mode .header-doc-title"]
      .select { |selector| declarations(css, selector).key?("opacity") }

    expect(faded).to eq([])
    ["[data-theme=\"oled\"] .doc-footer", "[data-theme=\"oled\"] figcaption"]
      .each do |selector|
        expect(declarations(css, selector)["color"])
          .to eq("var(--color-text-muted)")
      end
  end

  it "holds white header text at 4.5:1 along the whole sepia gradient" do
    gradient = declarations(styles("iso"),
                            "[data-theme=\"sepia\"] .doc-header")["background"]
    stops = gradient.scan(/#\h{3,6}/)

    expect(stops).not_to be_empty
    expect(stops.map { |stop| contrast("#fff", stop) }.min).to be >= 4.5
  end
end
