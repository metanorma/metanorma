# frozen_string_literal: true

module Metanorma
  module Document
    module Bilingual
      # The bilingual reader's own chrome: the stylesheet, the language
      # switcher bar and the view-toggle script injected into the merged
      # page. The page keeps the single-language reader's chrome (head,
      # header, sidebar TOC, scripts) and adds these on top.
      module Chrome
        # The bilingual bar's chrome labels: key in the document i18n
        # table (Metanorma::Html::BaseRenderer::CHROME_I18N_KEYS, emitted
        # as window.MN_LABELS) => default text. The bar renders these
        # defaults, elements carry the data-mn-label* keys, and both the
        # merger (from the zh page's labels or an explicit labels map) and
        # the runtime script substitute the document's translated strings.
        LABELS = {
          "bilingual_bar_title" => "双语对照",
          "bilingual_bar_subtitle" => "Bilingual edition",
          "bilingual_bar_aria" => "Language view 语言视图",
          "bilingual_view_both" => "对照",
          "bilingual_view_both_title" => "Side by side · 对照 (1)",
          "bilingual_view_zh" => "中文",
          "bilingual_view_zh_title" => "中文 (2)",
          "bilingual_view_en" => "EN",
          "bilingual_view_en_title" => "English (3)",
          "bilingual_colhead_zh" => "中文 · Chinese",
          "bilingual_colhead_en" => "English",
          "bilingual_solo_zh" => "中文 only",
          "bilingual_solo_en" => "EN only",
        }.freeze

        # Query parameter naming the language view (zh | en | both); the
        # script reads it on load (an explicit ?view= wins over the stored
        # preference) and keeps it in the URL as the view switches.
        VIEW_PARAM = "view"

        STYLE = <<~'CSS'
          <style id="mn-bilingual-style">
          :root { --mn-bilingual-gap: clamp(1.5rem, 3vw, 3.5rem); }
          .mn-bilingual-bar { position: sticky; top: var(--header-height, 52px); z-index: 70;
            margin: 0 0 1.75rem; padding: .5rem 0 .5rem;
            background: var(--color-bg, #fff);
            border-top: 1px solid var(--color-border, #e0e2ee);
            border-bottom: 1px solid var(--color-border, #e0e2ee);
            font-family: var(--font-sans, sans-serif); }
          .mn-bilingual-bar-row { display: flex; align-items: center; gap: .75rem; flex-wrap: wrap; }
          .mn-bilingual-brand { display: inline-flex; align-items: center; gap: .5rem; margin-right: auto; white-space: nowrap; }
          .mn-bilingual-brand svg { width: 20px; height: 20px; fill: currentColor; opacity: .8; flex: none; }
          .mn-bilingual-brand-zh { font-size: .92rem; font-weight: 600; letter-spacing: .08em; color: var(--color-text); }
          .mn-bilingual-brand-en { font-size: .66rem; letter-spacing: .16em; text-transform: uppercase; color: var(--color-text-muted); }
          .mn-bilingual-seg { display: inline-flex; align-items: center; padding: 2px; gap: 2px;
            border: 1px solid var(--color-border); border-radius: 999px; background: var(--color-bg-light); }
          .mn-bilingual-seg button { appearance: none; -webkit-appearance: none; border: 0; margin: 0; background: transparent;
            color: var(--color-text-light); font-family: inherit; font-size: .82rem; line-height: 1.3;
            padding: .34rem .95rem; border-radius: 999px; cursor: pointer;
            transition: background .16s ease, color .16s ease; }
          .mn-bilingual-seg button:hover { color: var(--color-text); background: var(--color-border); }
          .mn-bilingual-seg button[aria-pressed="true"] { background: var(--color-text); color: var(--color-bg); }
          .mn-bilingual-seg button:focus-visible { outline: 2px solid var(--color-text); outline-offset: 2px; }
          .toc-link.mn-bilingual-toc-active { background: rgba(156, 96, 193, 0.12); border-left-color: var(--mn-accent);
            color: var(--mn-primary); font-weight: 500; }
          [data-theme="dark"] .toc-link.mn-bilingual-toc-active { background: #1c2858; border-left-color: #6882d4; color: #d0d8f8; }
          [data-theme="sepia"] .toc-link.mn-bilingual-toc-active { background: #e0d4b0; border-left-color: #a67c20; color: #6b4423; }
          [data-theme="oled"] .toc-link.mn-bilingual-toc-active { background: #0a0a0a; border-left-color: #9C60C1; color: #f0f0f0; }
          .mn-bilingual-colheads { display: none; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
            column-gap: var(--mn-bilingual-gap); padding-top: .45rem; margin-top: .1rem;
            border-top: 1px solid var(--color-border); }
          body.mn-bilingual-view-both .mn-bilingual-colheads { display: grid; }
          .mn-bilingual-colheads span { font-size: .66rem; letter-spacing: .14em; text-transform: uppercase;
            color: var(--color-text-muted); }
          .mn-bilingual-colheads span::before { content: ""; display: inline-block; width: 6px; height: 6px;
            border-radius: 50%; background: var(--color-text-muted); margin-right: .45rem;
            vertical-align: middle; opacity: .7; }
          body.mn-bilingual-view-both .doc-content { max-width: min(96vw, 1500px); }
          .mn-bilingual-pair { position: relative; }
          .mn-bilingual-pair[id], .mn-bilingual-lang [id] { scroll-margin-top: calc(var(--header-height, 52px) + 96px); }
          body.mn-bilingual-view-both .mn-bilingual-pair { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
            column-gap: var(--mn-bilingual-gap); padding: 1.15rem 0 1.35rem; }
          body.mn-bilingual-view-both .mn-bilingual-pair + .mn-bilingual-pair { border-top: 1px solid var(--color-border); }
          body.mn-bilingual-view-both .mn-bilingual-pair::before { content: ""; position: absolute; top: .4rem; bottom: .4rem;
            left: 50%; width: 0; border-left: 1px solid var(--color-border); opacity: .7; pointer-events: none; }
          .mn-bilingual-pair > .mn-bilingual-lang { min-width: 0; }
          body.mn-bilingual-view-zh .mn-bilingual-lang-en, body.mn-bilingual-view-en .mn-bilingual-lang-zh { display: none !important; }
          body.mn-bilingual-view-zh .main-section > [data-mn-bilingual-lang="en"],
          body.mn-bilingual-view-en .main-section > [data-mn-bilingual-lang="zh"] { display: none !important; }
          body.mn-bilingual-view-zh .mn-bilingual-pair::before, body.mn-bilingual-view-en .mn-bilingual-pair::before { display: none; }
          body.mn-bilingual-view-both .mn-bilingual-pair.mn-bilingual-pair-solo { display: block; }
          body.mn-bilingual-view-both .mn-bilingual-pair.mn-bilingual-pair-solo::before { display: none; }
          .mn-bilingual-solo-tag { display: inline-block; margin-top: .35rem; padding: .12rem .55rem;
            font-size: .62rem; letter-spacing: .1em; text-transform: uppercase;
            color: var(--color-text-muted); border: 1px solid var(--color-border); border-radius: 999px; }
          body.mn-bilingual-view-zh .mn-bilingual-solo-tag, body.mn-bilingual-view-en .mn-bilingual-solo-tag { display: none; }
          body.mn-bilingual-view-zh .mn-bilingual-pair.mn-bilingual-pair-solo.mn-bilingual-solo-en,
          body.mn-bilingual-view-en .mn-bilingual-pair.mn-bilingual-pair-solo.mn-bilingual-solo-zh { display: none !important; }
          body.mn-bilingual-view-en .toc-nav .mn-bilingual-toc-zh { display: none !important; }
          body:not(.mn-bilingual-view-en) .toc-nav .mn-bilingual-toc-en { display: none !important; }
          @media (max-width: 1023px) {
            .mn-bilingual-seg button[data-view="both"] { display: none; }
            body.mn-bilingual-view-both .mn-bilingual-pair { display: block; padding: 0 0 .9rem; border-top: 0; }
            body.mn-bilingual-view-both .mn-bilingual-pair::before { display: none; }
            body.mn-bilingual-view-both .mn-bilingual-colheads { display: none; }
            body.mn-bilingual-view-both .mn-bilingual-lang-en { display: none !important; }
          }
          @media print { .mn-bilingual-bar { display: none !important; } }
          </style>
        CSS

        BAR = <<~HTML.freeze
          <div class="mn-bilingual-bar" id="mn-bilingual-bar" data-mode="pair" data-view-param="#{VIEW_PARAM}">
            <div class="mn-bilingual-bar-row">
              <span class="mn-bilingual-brand">
                <svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><rect x="2" y="4" width="8.5" height="16" rx="1.5"/><rect x="13.5" y="4" width="8.5" height="16" rx="1.5" opacity=".55"/></svg>
                <span class="mn-bilingual-brand-zh" data-mn-label="bilingual_bar_title">双语对照</span>
                <span class="mn-bilingual-brand-en" data-mn-label="bilingual_bar_subtitle">Bilingual edition</span>
              </span>
              <div class="mn-bilingual-seg" role="group" aria-label="Language view 语言视图" data-mn-label-aria="bilingual_bar_aria">
                <button type="button" data-view="both" aria-pressed="true" title="Side by side · 对照 (1)" data-mn-label-title="bilingual_view_both_title" data-mn-label="bilingual_view_both">对照</button>
                <button type="button" data-view="zh" aria-pressed="false" title="中文 (2)" data-mn-label-title="bilingual_view_zh_title" data-mn-label="bilingual_view_zh">中文</button>
                <button type="button" data-view="en" aria-pressed="false" title="English (3)" data-mn-label-title="bilingual_view_en_title" data-mn-label="bilingual_view_en">EN</button>
              </div>
            </div>
            <div class="mn-bilingual-colheads" aria-hidden="true"><span data-mn-label="bilingual_colhead_zh">中文 · Chinese</span><span data-mn-label="bilingual_colhead_en">English</span></div>
          </div>
        HTML

        SCRIPT = <<~'JS'
          <script id="mn-bilingual-script">
          (function () {
            var body = document.body;
            var bar = document.getElementById('mn-bilingual-bar');
            if (!body || !bar) return;
            var mode = bar.getAttribute('data-mode') || 'pair';
            var mq = window.matchMedia('(max-width: 1023px)');
            var KEY = 'mn-bilingual-view';
            // ?view=zh|en|both deep-links the language view; the script
            // honours it over the stored preference and keeps the URL in
            // step with the view as it switches.
            var PARAM = bar.getAttribute('data-view-param') || 'view';
            var root = document.documentElement;
            var origLang = root.getAttribute('lang') || 'zh';
            var buttons = Array.prototype.slice.call(document.querySelectorAll('#mn-bilingual-bar .mn-bilingual-seg button'));
            function label(key, fallback) {
              var map = window.MN_LABELS;
              var value = map ? map[key] : undefined;
              return typeof value === 'string' && value ? value : fallback;
            }
            function applyLabels() {
              var els = document.querySelectorAll('[data-mn-label], [data-mn-label-title], [data-mn-label-aria]');
              for (var i = 0; i < els.length; i++) {
                var el = els[i];
                var k = el.getAttribute('data-mn-label');
                var text = k ? label(k, null) : null;
                if (text) el.textContent = text;
                var kt = el.getAttribute('data-mn-label-title');
                var title = kt ? label(kt, null) : null;
                if (title) el.setAttribute('title', title);
                var ka = el.getAttribute('data-mn-label-aria');
                var aria = ka ? label(ka, null) : null;
                if (aria) el.setAttribute('aria-label', aria);
              }
            }
            function viewFromUrl() {
              try {
                if (window.URL && window.URLSearchParams) {
                  return new URL(window.location.href).searchParams.get(PARAM);
                }
              } catch (e) {}
              var m = new RegExp('[?&]' + PARAM + '=([a-z]+)').exec(window.location.search);
              return m ? m[1] : null;
            }
            function syncUrl(view) {
              try {
                if (window.history && window.history.replaceState && window.URL) {
                  var url = new URL(window.location.href);
                  url.searchParams.set(PARAM, view);
                  window.history.replaceState(null, '', url.toString());
                }
              } catch (e) {}
            }
            function allowed(v) {
              if (mode === 'toggle') return v === 'zh' || v === 'en';
              return v !== 'both' || !mq.matches;
            }
            function apply(view, keepUrl) {
              if (view !== 'zh' && view !== 'en' && view !== 'both') view = 'both';
              if (!allowed(view)) view = mode === 'toggle' ? 'zh' : (mq.matches ? 'zh' : 'both');
              body.classList.remove('mn-bilingual-view-zh', 'mn-bilingual-view-en', 'mn-bilingual-view-both');
              body.classList.add('mn-bilingual-view-' + view);
              for (var i = 0; i < buttons.length; i++) {
                buttons[i].setAttribute('aria-pressed', buttons[i].getAttribute('data-view') === view ? 'true' : 'false');
              }
              root.setAttribute('lang', view === 'en' ? 'en' : origLang);
              try { localStorage.setItem(KEY, view); } catch (e) {}
              if (!keepUrl) syncUrl(view);
              activeToc();
            }
            function activeToc() {
              var stale = document.querySelectorAll('.toc-link.mn-bilingual-toc-active');
              for (var k = 0; k < stale.length; k++) stale[k].classList.remove('mn-bilingual-toc-active');
              var list = document.querySelector(body.classList.contains('mn-bilingual-view-en') ? '.mn-bilingual-toc-en' : '.mn-bilingual-toc-zh');
              if (!list) return;
              var links = Array.prototype.slice.call(list.querySelectorAll('.toc-link'));
              var cut = Math.max(200, window.innerHeight * 0.3);
              var active = null;
              for (var i = 0; i < links.length; i++) {
                var id = links[i].getAttribute('data-target');
                var el = id && document.getElementById(id);
                if (!el) continue;
                if (el.getBoundingClientRect().top <= cut) active = links[i]; else break;
              }
              if (active) active.classList.add('mn-bilingual-toc-active');
            }
            var tocTick = false;
            window.addEventListener('scroll', function () {
              if (tocTick) return;
              tocTick = true;
              window.requestAnimationFrame(function () { tocTick = false; activeToc(); });
            }, { passive: true });
            buttons.forEach(function (b) {
              b.addEventListener('click', function () { apply(b.getAttribute('data-view')); });
            });
            document.addEventListener('keydown', function (e) {
              if (e.defaultPrevented || e.metaKey || e.ctrlKey || e.altKey) return;
              var t = e.target;
              if (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.tagName === 'SELECT' || t.isContentEditable)) return;
              if (mode === 'toggle') {
                if (e.key === '1') apply('zh');
                else if (e.key === '2') apply('en');
              } else {
                if (e.key === '1') apply('both');
                else if (e.key === '2') apply('zh');
                else if (e.key === '3') apply('en');
              }
            });
            applyLabels();
            var urlView = viewFromUrl();
            var saved = null;
            try { saved = localStorage.getItem(KEY); } catch (e) {}
            if (!saved || !allowed(saved)) saved = null;
            var initial = urlView && allowed(urlView) ? urlView : (saved || (mode === 'toggle' || mq.matches ? 'zh' : 'both'));
            apply(initial, true);
            if (urlView && urlView !== initial) syncUrl(initial);
            var onChange = function () { if (mq.matches && body.classList.contains('mn-bilingual-view-both')) apply('zh'); };
            if (mq.addEventListener) mq.addEventListener('change', onChange);
            else if (mq.addListener) mq.addListener(onChange);
          })();
          </script>
        JS
      end
    end
  end
end
