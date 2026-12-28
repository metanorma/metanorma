// Keyboard shortcuts panel (? key or button)
(function() {
  var R = window.MetanormaReader;
  var panel = null;

  var shortcuts = [
    { key: '/', desc: R.label('shortcut_search', 'Search') },
    { key: 'j / ]', desc: R.label('shortcut_next_section', 'Next section') },
    { key: 'k / [', desc: R.label('shortcut_prev_section', 'Previous section') },
    { key: 'Home', desc: R.label('shortcut_top', 'Scroll to top') },
    { key: 'End', desc: R.label('shortcut_bottom', 'Scroll to bottom') },
    { key: 't', desc: R.label('shortcut_toc_toggle', 'Toggle table of contents (mobile)') },
    { key: 'g', desc: R.label('glossary', 'Glossary') },
    { key: 'r', desc: R.label('reading_mode', 'Reading mode') },
    { key: 'd', desc: R.label('shortcut_theme', 'Cycle theme (light/sepia/dark/OLED)') },
    { key: 'Escape', desc: R.label('shortcut_close', 'Close panel') },
    { key: '?', desc: R.label('shortcut_help', 'This help') }
  ];

  function buildPanel() {
    if (panel) return panel;
    panel = document.createElement('div');
    panel.className = 'shortcuts-panel';
    panel.setAttribute('role', 'dialog');
    panel.setAttribute('aria-label', R.label('keyboard_shortcuts', 'Keyboard shortcuts'));

    var html = '<div class="shortcuts-inner">';
    html += '<div class="shortcuts-title">' + R.label('keyboard_shortcuts', 'Keyboard Shortcuts') + '</div><div class="shortcuts-list">';
    shortcuts.forEach(function(s) {
      html += '<div class="shortcuts-row">';
      html += '<kbd>' + s.key.replace(/ /g, '</kbd> <kbd>') + '</kbd>';
      html += '<span class="shortcuts-desc">' + s.desc + '</span>';
      html += '</div>';
    });
    html += '</div></div>';
    panel.innerHTML = html;
    document.body.appendChild(panel);

    panel.addEventListener('click', function(e) {
      if (e.target === panel) close();
    });
    return panel;
  }

  function open() {
    buildPanel();
    panel.classList.add('shortcuts-visible');
  }

  function close() {
    if (panel) panel.classList.remove('shortcuts-visible');
  }

  function toggle() {
    if (panel && panel.classList.contains('shortcuts-visible')) {
      close();
    } else {
      open();
    }
  }

  // Wire up the header button
  var shortcutsBtn = document.getElementById('shortcuts-btn');
  if (shortcutsBtn) {
    shortcutsBtn.addEventListener('click', function(e) {
      e.preventDefault();
      toggle();
    });
  }

  document.addEventListener('keydown', function(e) {
    var el = document.activeElement;
    if (el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.isContentEditable)) return;

    if (e.key === '?') {
      e.preventDefault();
      toggle();
    }
    if (e.key === 'Escape' && panel && panel.classList.contains('shortcuts-visible')) {
      close();
    }
  });

  R.shortcuts = { open: open, close: close, toggle: toggle };
})();
