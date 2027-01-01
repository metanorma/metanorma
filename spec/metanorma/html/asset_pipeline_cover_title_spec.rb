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
  let(:stages) { [nil, "Published"] }

  def with_viewport(**options)
    browser = Ferrum::Browser.new
    browser.set_viewport(**options)
    yield browser
  ensure
    browser&.quit
  end

  def cover_html(markup)
    <<~HTML
      <!doctype html>
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>#{described_class.new.compile_css}</style>
      #{markup}
    HTML
  end

  def centered_cover(title)
    <<~HTML
      <section class="title-section">
        <h1 class="cover-title">#{title}</h1>
      </section>
    HTML
  end

  # Hidden overflow can clip the text without making the page scroll.
  def title_bounds(browser, title)
    browser.content = cover_html(centered_cover(title))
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
      with_viewport(width: width, height: 800, mobile: true) do |browser|
        titles.each { |title| expect_title_to_fit(browser, title) }
      end
    end
  end

  def grid_cover(stage)
    assigns = {
      "title" => "Cereals and pulses — Specifications and test methods — Rice",
      "doctype" => "international-standard",
      "stage" => stage,
    }
    Metanorma::Html::StandardRenderer.new
      .render_liquid("_standard_cover.html.liquid", assigns)
  end

  def split_words(browser)
    browser.evaluate(<<~JS)
      (() => {
        const text = document.querySelector('.cover-body .cover-title span').firstChild;
        const range = document.createRange();
        const split = [];
        for (const word of text.data.matchAll(/[a-z]+/gi)) {
          range.setStart(text, word.index);
          range.setEnd(text, word.index + word[0].length);
          if (range.getClientRects().length > 1) split.push(word[0]);
        }
        return split;
      })()
    JS
  end

  def expect_grid_words_to_fit(browser, stage)
    browser.content = cover_html(grid_cover(stage))
    aggregate_failures(stage || "no stage") do
      expect(split_words(browser)).to be_empty
    end
  end

  [768, 1024, 1280].each do |width|
    it "keeps grid title words intact at #{width}px", :aggregate_failures do
      with_viewport(width: width, height: 900) do |browser|
        stages.each { |stage| expect_grid_words_to_fit(browser, stage) }
      end
    end
  end
end
