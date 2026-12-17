# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Deterministic static shell runtime emitted when no built frontend
      # bundle is available. It loads the versioned SiteBundle, renders the
      # current route's static data chunk from its HTML content and handles
      # client-side route changes and deep links without a backend.
      module SpaRuntime
        module_function

        def default_dist_path
          site = File.expand_path("../../../../frontend/dist-site", __dir__)
          return site if File.directory?(site)

          File.expand_path("../../../../frontend/dist", __dir__)
        end

        def script(schema_version: SiteBundle::SCHEMA_VERSION,
                   contract_version: SiteBundle::CONTRACT_VERSION)
          format(SCRIPT_TEMPLATE,
                 schema_version: schema_version,
                 contract_version: contract_version)
        end

        def stylesheet
          Styles::CONTENT
        end

        SCRIPT_TEMPLATE = <<~JS
          (function () {
            'use strict';
            var SUPPORTED_SCHEMA = '%<schema_version>s';
            var SUPPORTED_CONTRACT = '%<contract_version>s';
            var app = document.getElementById('metanorma-app');
            if (!app) { return; }
            var bundleUrl = app.getAttribute('data-bundle') || 'site-bundle.json';
            var assetRoot = bundleUrl.replace(/[^/]*$/, '');
            var startRoute = app.getAttribute('data-start-route') || '/';
            var basePath = app.getAttribute('data-base-path') || '';
            var announcer = document.getElementById('route-announcer');

            function esc(value) {
              return String(value == null ? '' : value).replace(/[&<>"]/g, function (c) {
                return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c];
              });
            }

            function announce(message) {
              if (announcer) { announcer.textContent = message; }
            }

            function compatible(actual, supported) {
              var a = String(actual || '').split('.');
              var s = String(supported || '').split('.');
              return a[0] === s[0] && parseInt(a[1] || '0', 10) <= parseInt(s[1] || '0', 10);
            }

            function showError(message) {
              app.innerHTML = '<div class="route-error" role="alert"><h1>Unable to render site</h1><p>' + esc(message) + '</p></div>';
              app.setAttribute('tabindex', '-1');
              if (typeof app.focus === 'function') { app.focus(); }
            }

            function normalize(path) {
              var value = String(path || '/');
              value = value.replace(/\\/+$/, '');
              return value === '' ? '/' : value;
            }

            function findRoute(bundle, path) {
              var routes = bundle.routes || [];
              var target = normalize(path);
              for (var i = 0; i < routes.length; i++) {
                var route = routes[i];
                if (normalize(route.path) === target) { return route; }
                var aliases = route.aliases || [];
                for (var j = 0; j < aliases.length; j++) {
                  if (normalize(aliases[j]) === target) { return route; }
                }
              }
              return null;
            }

            function entryHtml(entry) {
              var content = (entry.content && entry.content.html) || '';
              if (!content) { content = '<h1>' + esc(entry.title || '') + '</h1>'; }
              var crumb = (entry.breadcrumb || []).map(function (item) {
                return esc(item.title || '');
              }).join(' / ');
              var links = (entry.links || []).filter(function (link) {
                return link.route;
              }).map(function (link) {
                return '<li><a href="' + esc(link.route) + '">' + esc(link.title || link.target) + '</a></li>';
              }).join('');
              return '<article class="site-entry" id="' + esc(entry.anchor || entry.id) + '" data-entry-id="' + esc(entry.id) + '">' +
                content +
                (entry.description ? '<p class="entry-description">' + esc(entry.description) + '</p>' : '') +
                (crumb ? '<p class="entry-breadcrumb">' + crumb + '</p>' : '') +
                (links ? '<ul class="entry-links">' + links + '</ul>' : '') +
                '</article>';
            }

            function renderChunk(bundle, route, chunk) {
              var entries = (chunk && chunk.entries) || [];
              var body = entries.map(entryHtml).join('') ||
                '<p class="empty-state">No content for this route.</p>';
              app.innerHTML = '<main id="main-content" tabindex="-1">' + body + '</main>';
              var main = document.getElementById('main-content') || app;
              if (typeof main.focus === 'function') { main.focus(); }
              var siteName = (bundle.metadata && (bundle.metadata.site_name || bundle.metadata.title)) || '';
              document.title = route.title ? route.title + (siteName ? ' — ' + siteName : '') : siteName;
              var canonical = (chunk && chunk.route && chunk.route.canonical_url) || route.path;
              var link = document.querySelector('link[rel="canonical"]');
              if (!link) {
                link = document.createElement('link');
                link.setAttribute('rel', 'canonical');
                document.head.appendChild(link);
              }
              link.setAttribute('href', canonical);
              announce('Loaded ' + (route.title || route.path));
              if (typeof window.scrollTo === 'function') { window.scrollTo(0, 0); }
            }

            function loadRoute(bundle, route) {
              if (!route || !route.data_chunk) {
                showError('No route matches ' + window.location.pathname);
                return Promise.resolve();
              }
              return fetch(assetRoot + route.data_chunk).then(function (response) {
                if (!response.ok) { throw new Error('Failed to load route data: ' + route.data_chunk); }
                return response.json();
              }).then(function (chunk) {
                renderChunk(bundle, route, chunk);
              });
            }

            function resolveRoute(bundle, path) {
              var route = findRoute(bundle, path);
              if (route) { return route; }
              var fallback = (bundle.metadata && bundle.metadata.start_route) || startRoute;
              return findRoute(bundle, fallback) || (bundle.routes || [])[0];
            }

            function navigate(bundle, path, push) {
              var route = resolveRoute(bundle, path);
              if (push && window.history && window.history.pushState) {
                window.history.pushState({}, '', path);
              }
              return loadRoute(bundle, route).catch(function (error) {
                showError(error && error.message ? error.message : String(error));
              });
            }

            fetch(bundleUrl).then(function (response) {
              if (!response.ok) { throw new Error('Failed to load site bundle'); }
              return response.json();
            }).then(function (bundle) {
              if (!compatible(bundle.schema_version, SUPPORTED_SCHEMA) ||
                  !compatible(bundle.contract_version, SUPPORTED_CONTRACT)) {
                showError('Incompatible site bundle version ' + bundle.schema_version + ' / ' + bundle.contract_version);
                return;
              }
              window.__METANORMA_SITE_BUNDLE__ = bundle;
              document.addEventListener('click', function (event) {
                var target = event.target;
                while (target && target.tagName !== 'A') { target = target.parentNode; }
                if (!target) { return; }
                var href = target.getAttribute('href') || '';
                if (!href || href.charAt(0) === '#' || /^[a-z][a-z0-9+.-]*:/i.test(href)) { return; }
                if (basePath && href.indexOf(basePath) !== 0) { return; }
                if (!basePath && href.charAt(0) !== '/') { return; }
                event.preventDefault();
                navigate(bundle, href, true);
              });
              window.addEventListener('popstate', function () {
                navigate(bundle, window.location.pathname, false);
              });
              navigate(bundle, window.location.pathname, false);
            }).catch(function (error) {
              showError(error && error.message ? error.message : String(error));
            });
          })();
        JS

        module Styles
          CONTENT = <<~CSS
            :root { color-scheme: light dark; }
            body { margin: 0; font-family: system-ui, sans-serif; line-height: 1.5; }
            .site-entry { max-width: 60rem; margin: 0 auto; padding: 1rem 1.5rem; }
            .entry-content img { max-width: 100%; height: auto; }
            .entry-content table { border-collapse: collapse; }
            .entry-content th, .entry-content td { border: 1px solid CanvasText; padding: 0.25rem 0.5rem; }
            .entry-links { list-style: none; padding: 0; }
            .skip-link { position: absolute; left: -9999px; top: 0; }
            .skip-link:focus { left: 0; background: Canvas; padding: 0.5rem; z-index: 100; }
            .route-error { max-width: 40rem; margin: 2rem auto; padding: 1rem 1.5rem; }
          CSS
        end
      end
    end
  end
end
