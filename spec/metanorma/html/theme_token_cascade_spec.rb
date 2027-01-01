# frozen_string_literal: true

require "spec_helper"
require "metanorma/html"

# The engine's runtime-token bridge (base/_defaults.css) maps the site
# runtime variables (--site-*) onto the engine tokens. It is emitted before
# the theme's own token block: the theme's :root tokens win in the light
# theme, and the :root[data-theme=…] token blocks win in dark, sepia and
# oled — even when the theme also declares light --site-* variables.
RSpec.describe "HTML renderer theme token cascade" do
  let(:root_selector) do
    /\A(?::root|\[data-theme="[a-z]+"\]|:root\[data-theme="[a-z]+"\])\z/
  end

  def build_theme(extra_css: nil)
    Metanorma::Html::Theme.new(
      primary: "#0b5aa2",
      bg: "#fefefe",
      text_color: "#111111",
      dark_bg: "#101010",
      dark_text: "#eeeeee",
      extra_css: extra_css,
    )
  end

  def render_html(theme)
    root = Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">Doc</title><language>en</language></bibdata>
        <sections><clause id="c"><title>C</title><p>Text</p></clause></sections>
      </metanorma>
    XML
    Metanorma::Html::StandardRenderer.new.generate_full_document(root,
                                                                 theme: theme)
  end

  def root_token_rules(html)
    style = html[%r{<style>(.*?)</style>}m, 1]
    style.to_enum(:scan, /^([^\n{}]+)\{([^{}]*)\}/m).filter_map do
      selector = Regexp.last_match(1).strip
      body = Regexp.last_match(2)
      next unless selector.match?(root_selector)

      decls = {}
      body.scan(/(--[\w-]+)\s*:\s*([^;]+);/) { |k, v| decls[k] = v.strip }
      [selector, decls]
    end
  end

  def specificity(selector)
    attrs = selector.scan(/\[[^\]]+\]/).size
    pseudos = selector.scan(/:[a-z-]+/).size
    [0, attrs + pseudos, 0]
  end

  def selector_matches?(selector, mode)
    return true if selector == ":root"

    selector[/\[data-theme="([a-z]+)"\]/, 1] == mode
  end

  def winner(rules, name, mode)
    best = nil
    rules.each_with_index do |(selector, decls), order|
      next unless selector_matches?(selector, mode)

      value = decls[name]
      next if value.nil?

      rank = [specificity(selector), order]
      best = [rank, value] if best.nil? || (rank <=> best[0]).positive?
    end
    best&.last
  end

  def resolve(rules, name, mode, depth = 0)
    return nil if depth > 10

    evaluate(rules, winner(rules, name, mode), mode, depth)
  end

  def evaluate(rules, expr, mode, depth)
    return nil if expr.nil? || depth > 10

    expr = expr.strip
    match = expr.match(/\Avar\(\s*(--[\w-]+)\s*(?:,\s*(.*))?\)\z/m)
    return expr unless match

    resolve(rules, match[1], mode, depth + 1) ||
      evaluate(rules, match[2], mode, depth + 1)
  end

  def resolved_tokens(theme, mode)
    rules = root_token_rules(render_html(theme))
    [resolve(rules, "--color-bg", mode),
     resolve(rules, "--color-text", mode)]
  end

  it "lets the theme's light tokens win over the bridge defaults" do
    rules = root_token_rules(render_html(build_theme))

    aggregate_failures do
      expect(resolve(rules, "--color-bg", "light")).to eq("#fefefe")
      expect(resolve(rules, "--color-text", "light")).to eq("#111111")
      expect(resolve(rules, "--mn-primary", "light")).to eq("#0b5aa2")
    end
  end

  it "resolves dark mode to the theme's dark tokens" do
    expect(resolved_tokens(build_theme, "dark"))
      .to eq(["#101010", "#eeeeee"])
  end

  it "resolves sepia and oled to their own token blocks" do
    aggregate_failures do
      expect(resolved_tokens(build_theme, "sepia"))
        .to eq(["#f4edd8", "#3e2c1a"])
      expect(resolved_tokens(build_theme, "oled"))
        .to eq(["#000", "#e8e8e8"])
    end
  end

  # Their text is white: unset, each falls back to its own gradient.
  it "sets no header or cover background when the theme declares none" do
    rules = root_token_rules(render_html(Metanorma::Html::Theme.load("standoc")))

    expect(%w[--mn-header-bg --mn-cover-bg]
      .map { |name| resolve(rules, name, "light") }).to eq([nil, nil])
  end

  it "keeps the curved cover edge within the padding below the title" do
    css = render_html(Metanorma::Html::Theme.load("standoc"))
    curve = css[/\.title-section::after \{[^}]*height: min\(60px, (\d+)vh\)/, 1]
    paddings = css.scan(/\.title-section(?::not\S*)? \{[^}]*padding: ([^;]+);/)
      .map { |(value)| value.split[2] || value.split[0] }.grep(/vh\z/)

    expect(paddings.map(&:to_i).min).to be >= Integer(curve || 60)
  end

  it "keeps the dark tokens when the theme also declares light --site-* vars" do
    theme = build_theme(extra_css: <<~CSS)
      :root {
        --site-bg: #FFFFFF;
        --site-text: #132433;
        --site-color-primary: #00528C;
      }
    CSS

    aggregate_failures do
      expect(resolved_tokens(theme, "dark"))
        .to eq(["#101010", "#eeeeee"])
      expect(resolved_tokens(theme, "light"))
        .to eq(["#fefefe", "#111111"])
    end
  end
end
