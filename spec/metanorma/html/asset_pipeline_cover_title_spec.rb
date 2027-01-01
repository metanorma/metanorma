# frozen_string_literal: true

require "spec_helper"
require "metanorma/html"
require "ferrum"

RSpec.describe Metanorma::Html::AssetPipeline do
  let(:titles) do
    [
      "Electroencephalographically Sound Design",
      "Cybersecurity/Telecommunications Guide",
      "Using TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256 Suites",
    ]
  end

  def cover_html(title)
    <<~HTML
      <!doctype html>
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>#{described_class.new.compile_css}</style>
      <section class="title-section">
        <h1 class="cover-title">#{title}</h1>
      </section>
    HTML
  end

  # Hidden overflow can clip the text without making the page scroll.
  def title_bounds(browser, title)
    browser.content = cover_html(title)
    browser.evaluate(<<~JS)
      (() => {
        const cover = document.querySelector('.title-section').getBoundingClientRect();
        const text = document.createRange();
        text.selectNodeContents(document.querySelector('.cover-title'));
        const title = text.getBoundingClientRect();
        return {
          left: title.left, right: title.right, lines: text.getClientRects().length,
          start: Math.max(0, cover.left), end: Math.min(innerWidth, cover.right)
        };
      })()
    JS
  end

  def expect_title_to_fit(browser, title)
    bounds = title_bounds(browser, title)
    aggregate_failures(title) do
      expect(bounds["lines"]).to be > 1
      expect(bounds.values_at("left", "right"))
        .to all(be_between(bounds["start"], bounds["end"]))
    end
  end

  [320, 375, 430].each do |width|
    it "wraps centered cover titles at #{width}px", :aggregate_failures do
      browser = Ferrum::Browser.new
      browser.set_viewport(width: width, height: 800, mobile: true)
      titles.each { |title| expect_title_to_fit(browser, title) }
    ensure
      browser&.quit
    end
  end
end
