/* Metanorma site content enhancements: interactive content features shared
   by the SPA runtime and the pre-rendered multipage static site. */
(function () {
  'use strict';
  if (window.MetanormaSiteContent) { return; }

  var collator = (typeof Intl !== 'undefined' && Intl.Collator)
    ? new Intl.Collator(undefined, { numeric: true, sensitivity: 'base' })
    : null;

  function copyText(text, done) {
    function fallback() {
      try {
        var area = document.createElement('textarea');
        area.value = text;
        area.setAttribute('readonly', '');
        area.style.position = 'fixed';
        area.style.opacity = '0';
        document.body.appendChild(area);
        area.select();
        var ok = document.execCommand && document.execCommand('copy');
        area.remove();
        done(Boolean(ok));
      } catch (e) {
        done(false);
      }
    }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () { done(true); }, fallback);
    } else {
      fallback();
    }
  }

  function enhanceCodeCopy(root) {
    root.querySelectorAll('.sourcecode pre').forEach(function (pre) {
      if (pre.getAttribute('data-content-copy') === 'true') { return; }
      pre.setAttribute('data-content-copy', 'true');
      var wrapper = pre.parentElement;
      if (!wrapper) { return; }
      var btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'code-copy-btn';
      btn.textContent = 'Copy';
      btn.setAttribute('aria-label', 'Copy code to clipboard');
      btn.addEventListener('click', function () {
        copyText(pre.textContent || pre.innerText || '', function (ok) {
          btn.textContent = ok ? 'Copied!' : 'Copy failed';
          btn.classList.toggle('copied', ok);
          setTimeout(function () {
            btn.textContent = 'Copy';
            btn.classList.remove('copied');
          }, 1600);
        });
      });
      wrapper.appendChild(btn);
    });
  }

  function enhanceStemDropdowns(root) {
    root.querySelectorAll('.math-container[data-stem-formats]').forEach(function (el) {
      if (el.getAttribute('data-content-stem') === 'true') { return; }
      el.setAttribute('data-content-stem', 'true');
      var formats;
      try {
        formats = JSON.parse(el.getAttribute('data-stem-formats') || '{}');
      } catch (e) {
        return;
      }
      if (!formats || Object.keys(formats).length === 0) { return; }
      var dropdown = document.createElement('div');
      dropdown.className = 'stem-dropdown';
      var label = document.createElement('div');
      label.className = 'stem-dropdown-label';
      label.textContent = 'Source format';
      dropdown.appendChild(label);
      Object.keys(formats).forEach(function (key) {
        var row = document.createElement('div');
        row.className = 'stem-dropdown-row';
        var code = document.createElement('span');
        code.textContent = formats[key];
        row.appendChild(code);
        var btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'stem-copy-btn';
        btn.textContent = '⧉';
        btn.setAttribute('aria-label', 'Copy ' + key);
        btn.addEventListener('click', function (e) {
          e.stopPropagation();
          copyText(formats[key], function (ok) {
            btn.textContent = ok ? '✓' : '⧉';
            if (ok) { setTimeout(function () { btn.textContent = '⧉'; }, 1200); }
          });
        });
        row.appendChild(btn);
        dropdown.appendChild(row);
      });
      el.appendChild(dropdown);
    });
  }

  function enhanceTableSort(root) {
    root.querySelectorAll('table.sortable, table[data-sortable]').forEach(function (table) {
      if (table.getAttribute('data-content-sort') === 'true') { return; }
      table.setAttribute('data-content-sort', 'true');
      var headRows = table.tHead ? Array.prototype.slice.call(table.tHead.rows) : [];
      if (!headRows.length) { return; }
      var bodyRows = [];
      Array.prototype.slice.call(table.tBodies).forEach(function (tbody) {
        Array.prototype.slice.call(tbody.rows).forEach(function (row) {
          bodyRows.push(row);
          row.setAttribute('data-sort-original', String(bodyRows.length));
        });
      });
      if (!bodyRows.length) { return; }
      var hasBodyRowspan = Array.prototype.slice.call(table.querySelectorAll('tbody td')).some(function (cell) {
        return parseInt(cell.getAttribute('rowspan') || '1', 10) > 1;
      });
      if (hasBodyRowspan) { return; }

      var lastRow = headRows[headRows.length - 1];
      var columns = [];
      var column = 0;
      Array.prototype.slice.call(lastRow.cells).forEach(function (cell) {
        var span = Math.max(1, parseInt(cell.getAttribute('colspan') || '1', 10) || 1);
        columns.push({ cell: cell, index: column, span: span });
        column += span;
      });
      if (!columns.length) { return; }

      var state = { column: null, direction: 'ascending' };

      function cellText(cell) {
        return (cell ? (cell.textContent || '') : '').replace(/\s+/g, ' ').trim();
      }

      function cellFor(row, index) {
        var col = 0;
        var cells = Array.prototype.slice.call(row.cells || []);
        for (var i = 0; i < cells.length; i++) {
          var span = Math.max(1, parseInt(cells[i].getAttribute('colspan') || '1', 10) || 1);
          if (index >= col && index < col + span) { return cells[i]; }
          col += span;
        }
        return null;
      }

      function compareValues(a, b) {
        var numA = /^[+-]?(?:(?:\d{1,3}(?:[,\s]\d{3})+|\d+)(?:\.\d+)?|\.\d+)\s*%?$/.test(a)
          ? Number(a.replace(/%$/, '').replace(/[,\s]/g, '')) : null;
        var numB = /^[+-]?(?:(?:\d{1,3}(?:[,\s]\d{3})+|\d+)(?:\.\d+)?|\.\d+)\s*%?$/.test(b)
          ? Number(b.replace(/%$/, '').replace(/[,\s]/g, '')) : null;
        if (numA !== null && numB !== null) { return numA === numB ? 0 : (numA < numB ? -1 : 1); }
        if (collator) { return collator.compare(a, b); }
        return a < b ? -1 : (a > b ? 1 : 0);
      }

      function applySort(index, direction) {
        var multiplier = direction === 'descending' ? -1 : 1;
        Array.prototype.slice.call(table.tBodies).forEach(function (tbody) {
          var rows = Array.prototype.slice.call(tbody.rows);
          rows.sort(function (a, b) {
            var aText = cellText(cellFor(a, index));
            var bText = cellText(cellFor(b, index));
            var aEmpty = aText === '';
            var bEmpty = bText === '';
            if (aEmpty !== bEmpty) { return aEmpty ? 1 : -1; }
            var cmp = compareValues(aText, bText) * multiplier;
            if (cmp !== 0) { return cmp; }
            return Number(a.getAttribute('data-sort-original') || 0) -
              Number(b.getAttribute('data-sort-original') || 0);
          });
          rows.forEach(function (row) { tbody.appendChild(row); });
        });
        columns.forEach(function (entry) {
          var sortableCell = entry.cell;
          var current = entry.index === index ? direction : 'none';
          sortableCell.setAttribute('aria-sort', current);
          var indicator = sortableCell.querySelector('.table-sort-indicator');
          if (indicator) {
            indicator.textContent = entry.index === index
              ? (direction === 'ascending' ? '▲' : '▼') : '↕';
          }
        });
      }

      columns.forEach(function (entry) {
        var cell = entry.cell;
        var label = cellText(cell) || 'column';
        var button = document.createElement('button');
        button.type = 'button';
        button.className = 'table-sort-button';
        button.setAttribute('aria-label', 'Sort by ' + label);
        var labelSpan = document.createElement('span');
        labelSpan.className = 'table-sort-label';
        while (cell.firstChild) { labelSpan.appendChild(cell.firstChild); }
        var indicator = document.createElement('span');
        indicator.className = 'table-sort-indicator';
        indicator.setAttribute('aria-hidden', 'true');
        indicator.textContent = '↕';
        button.appendChild(labelSpan);
        button.appendChild(indicator);
        cell.appendChild(button);
        cell.setAttribute('aria-sort', 'none');
        button.addEventListener('click', function () {
          var nextDirection = state.column === entry.index && state.direction === 'ascending'
            ? 'descending' : 'ascending';
          state = { column: entry.index, direction: nextDirection };
          applySort(entry.index, nextDirection);
        });
      });
    });
  }

  var searchIndexCache = null;

  function loadSearchIndex(url) {
    if (searchIndexCache) { return Promise.resolve(searchIndexCache); }
    if (typeof fetch !== 'function') { return Promise.resolve({ documents: [] }); }
    return fetch(url, { headers: { Accept: 'application/json' } })
      .then(function (response) { return response.ok ? response.json() : { documents: [] }; })
      .then(function (data) { searchIndexCache = data || { documents: [] }; return searchIndexCache; })
      .catch(function () { return { documents: [] }; });
  }

  function normalizeSearch(value) {
    return String(value || '').toLowerCase()
      .normalize('NFD').replace(/[\u0300-\u036f]/g, '')
      .replace(/\s+/g, ' ').trim();
  }

  function searchScore(doc, tokens) {
    var title = normalizeSearch(doc.title);
    var headings = normalizeSearch((doc.headings || []).join(' '));
    var excerpt = normalizeSearch(doc.excerpt);
    var id = normalizeSearch(doc.id);
    var kind = normalizeSearch(doc.kind);
    var haystack = [title, headings, excerpt, id, kind].join(' ');
    for (var i = 0; i < tokens.length; i++) {
      if (haystack.indexOf(tokens[i]) === -1) { return 0; }
    }
    var score = 0;
    tokens.forEach(function (token) {
      if (title === token) { score += 120; }
      else if (title.indexOf(token) === 0) { score += 80; }
      else if (title.indexOf(token) !== -1) { score += 55; }
      else if (headings.indexOf(token) !== -1) { score += 30; }
      else if (excerpt.indexOf(token) !== -1) { score += 12; }
      else { score += 1; }
    });
    return score + Math.max(0, 10 - tokens.length);
  }

  function enhanceStaticSearch(root) {
    var overlays = root.querySelectorAll('[data-search-overlay]');
    if (!overlays.length) { return; }
    overlays.forEach(function (overlay) {
      if (overlay.getAttribute('data-content-search') === 'true') { return; }
      overlay.setAttribute('data-content-search', 'true');
      var input = overlay.querySelector('[data-search-input]');
      var results = overlay.querySelector('[data-search-results]');
      var status = overlay.querySelector('[data-search-status]');
      var closeBtn = overlay.querySelector('[data-search-close]');
      var indexUrl = overlay.getAttribute('data-search-index') || 'assets/search-index.json';
      var noResults = overlay.getAttribute('data-search-no-results') || 'No results found';
      var openers = document.querySelectorAll('[data-search-open]');
      var previous = null;
      var documents = [];
      var loaded = false;

      function close() {
        overlay.hidden = true;
        if (previous && typeof previous.focus === 'function') { previous.focus(); }
      }

      function open() {
        previous = document.activeElement;
        overlay.hidden = false;
        loadSearchIndex(indexUrl).then(function (data) {
          documents = Array.isArray(data.documents) ? data.documents : [];
          loaded = true;
        });
        if (input) { input.focus(); input.select && input.select(); }
      }

      function render() {
        if (!results) { return; }
        results.innerHTML = '';
        var query = input ? input.value.trim() : '';
        if (!query) {
          if (status) { status.textContent = loaded ? 'Browse ' + documents.length + ' pages' : 'Loading search index...'; }
          return;
        }
        var tokens = normalizeSearch(query).split(' ').filter(Boolean);
        if (!tokens.length) { return; }
        var matches = documents.map(function (doc) { return { doc: doc, score: searchScore(doc, tokens) }; })
          .filter(function (item) { return item.score > 0; })
          .sort(function (a, b) {
            if (b.score !== a.score) { return b.score - a.score; }
            return String(a.doc.title || '').localeCompare(String(b.doc.title || ''));
          })
          .slice(0, 40);
        if (status) {
          status.textContent = matches.length
            ? matches.length + (matches.length === 1 ? ' result' : ' results')
            : noResults;
        }
        matches.forEach(function (item) {
          var li = document.createElement('li');
          var link = document.createElement('a');
          link.className = 'site-search-result';
          link.href = item.doc.route || '#';
          var title = document.createElement('span');
          title.className = 'site-search-result-title';
          title.textContent = item.doc.title || item.doc.route || item.doc.id || '';
          var meta = document.createElement('span');
          meta.className = 'site-search-result-meta';
          meta.textContent = [item.doc.kind, item.doc.route].filter(Boolean).join(' · ');
          link.appendChild(title);
          link.appendChild(meta);
          li.appendChild(link);
          results.appendChild(li);
        });
      }

      openers.forEach(function (button) {
        if (button.getAttribute('data-content-search-open') === 'true') { return; }
        button.setAttribute('data-content-search-open', 'true');
        button.addEventListener('click', function (event) { event.preventDefault(); open(); });
      });
      if (input) { input.addEventListener('input', render); }
      if (closeBtn) { closeBtn.addEventListener('click', close); }
      overlay.addEventListener('click', function (event) { if (event.target === overlay) { close(); } });
      document.addEventListener('keydown', function (event) {
        if (event.key === 'Escape' && !overlay.hidden) { event.preventDefault(); close(); }
        var target = event.target || {};
        var editing = target.tagName === 'INPUT' || target.tagName === 'TEXTAREA' ||
          target.isContentEditable || overlay.contains(target && target.nodeType ? target : null);
        if (overlay.hidden && !editing &&
            ((event.key === '/' && !event.metaKey && !event.ctrlKey && !event.altKey) ||
             ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'k'))) {
          event.preventDefault();
          open();
        }
      });
    });
  }

  function enhanceThemeControls(root) {
    root.querySelectorAll('[data-theme-toggle]').forEach(function (btn) {
      if (btn.getAttribute('data-content-theme') === 'true') { return; }
      btn.setAttribute('data-content-theme', 'true');
      btn.addEventListener('click', function () {
        var doc = document.documentElement;
        var modes = (doc.getAttribute('data-theme-modes') || 'light,dark,system')
          .split(',').map(function (m) { return m.trim(); }).filter(Boolean);
        if (!modes.length) { return; }
        var current = doc.getAttribute('data-theme-mode') || 'system';
        var index = modes.indexOf(current);
        var next = modes[(index + 1) % modes.length];
        var resolved = next;
        if (next === 'system') {
          var prefersDark = window.matchMedia &&
            window.matchMedia('(prefers-color-scheme: dark)').matches;
          resolved = prefersDark ? 'dark' : 'light';
        }
        doc.setAttribute('data-theme', resolved);
        doc.setAttribute('data-theme-mode', next);
        doc.style.colorScheme = (resolved === 'dark' || resolved === 'oled' || resolved === 'night')
          ? 'dark' : 'light';
        try { localStorage.setItem('metanorma-site-theme', next); } catch (e) {}
        btn.setAttribute('aria-label', 'Color theme: ' + next);
      });
    });
  }

  function enhancePageActions(root) {
    root.querySelectorAll('[data-copy-link]').forEach(function (btn) {
      if (btn.getAttribute('data-content-copy-link') === 'true') { return; }
      btn.setAttribute('data-content-copy-link', 'true');
      btn.addEventListener('click', function () {
        copyText(window.location.href, function (ok) {
          var label = btn.querySelector('.entry-action-label');
          var old = label ? label.textContent : '';
          if (label) { label.textContent = ok ? 'Link copied' : 'Copy failed'; }
          btn.setAttribute('aria-label', ok ? 'Link copied' : 'Copy link failed');
          setTimeout(function () {
            if (label) { label.textContent = old || 'Copy link'; }
            btn.setAttribute('aria-label', 'Copy link to this page');
          }, 1800);
        });
      });
    });
    root.querySelectorAll('[data-print-page]').forEach(function (btn) {
      if (btn.getAttribute('data-content-print') === 'true') { return; }
      btn.setAttribute('data-content-print', 'true');
      btn.addEventListener('click', function () {
        if (typeof window.print === 'function') { window.print(); }
      });
    });
  }

  function enhanceLightbox() {
    if (document.documentElement.getAttribute('data-content-lightbox') === 'true') { return; }
    document.documentElement.setAttribute('data-content-lightbox', 'true');
    document.addEventListener('click', function (e) {
      var img = e.target.closest && e.target.closest(
        '.entry-content img, .doc-content figure img, .doc-content img:not(.brand-logo img):not(.footer-mn-logo img)'
      );
      if (!img || img.naturalWidth < 100 || img.naturalHeight < 100) { return; }
      if (img.closest('a')) { return; }
      var overlay = document.createElement('div');
      overlay.className = 'lightbox-overlay';
      var inner = document.createElement('div');
      inner.className = 'lightbox-inner';
      var clone = document.createElement('img');
      clone.src = img.src;
      clone.alt = img.alt || '';
      inner.appendChild(clone);
      var figure = img.closest('figure');
      if (figure) {
        var caption = figure.querySelector('figcaption');
        if (caption) {
          var captionClone = document.createElement('div');
          captionClone.className = 'lightbox-caption';
          captionClone.innerHTML = caption.innerHTML;
          inner.appendChild(captionClone);
        }
      }
      overlay.appendChild(inner);
      document.body.appendChild(overlay);
      overlay.addEventListener('click', function () { overlay.remove(); });
    });
    document.addEventListener('keydown', function (e) {
      if (e.key === 'Escape') {
        var open = document.querySelector('.lightbox-overlay');
        if (open) { open.remove(); }
      }
    });
  }

  function enhance(root) {
    var scope = root && root.querySelectorAll ? root : document;
    enhanceCodeCopy(scope);
    enhanceStemDropdowns(scope);
    enhanceTableSort(scope);
    enhanceThemeControls(scope);
    enhancePageActions(scope);
    enhanceStaticSearch(scope);
  }

  enhanceLightbox();
  document.addEventListener('metanorma:content', function (event) {
    enhance(event && event.detail && event.detail.root || document);
  });
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', function () { enhance(document); });
  } else {
    enhance(document);
  }
  window.MetanormaSiteContent = { enhance: enhance };
})();
