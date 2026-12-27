// Scrollable regions: overflow containers (wide tables, formulas, code
// blocks) get keyboard focus so their content can be scrolled without a
// pointer; they are labelled from the document i18n table.
(function() {
  var R = window.MetanormaReader;

  function scrollerKinds() {
    return [
      ['.table-scroll-wrapper', R.label('scrollable_table', 'Scrollable table')],
      ['.formula-main', R.label('scrollable_formula', 'Scrollable formula')],
      ['.formula-main > math', R.label('scrollable_formula', 'Scrollable formula')],
      ['.math-container', R.label('scrollable_formula', 'Scrollable formula')],
      ['pre', R.label('scrollable_code', 'Scrollable code')]
    ];
  }

  function syncScrollers() {
    var kinds = scrollerKinds();
    for (var k = 0; k < kinds.length; k++) {
      var els = document.querySelectorAll(kinds[k][0]);
      for (var i = 0; i < els.length; i++) {
        var el = els[i];
        var scrolls = el.scrollWidth > el.clientWidth ||
          el.scrollHeight > el.clientHeight;
        if (scrolls && !el.hasAttribute('data-sc-focus')) {
          el.setAttribute('tabindex', '0');
          // <math> only accepts its own ARIA role: make it focusable only.
          if (el.tagName.toLowerCase() !== 'math') {
            el.setAttribute('role', 'group');
            el.setAttribute('aria-label', kinds[k][1]);
          }
          el.setAttribute('data-sc-focus', '1');
        } else if (!scrolls && el.hasAttribute('data-sc-focus')) {
          el.removeAttribute('tabindex');
          el.removeAttribute('role');
          el.removeAttribute('aria-label');
          el.removeAttribute('data-sc-focus');
        }
      }
    }
  }

  var timer = 0;
  function queueSync() {
    if (timer) clearTimeout(timer);
    timer = setTimeout(function() { timer = 0; syncScrollers(); }, 120);
  }

  function init() {
    syncScrollers();
    if (document.fonts && document.fonts.ready) {
      document.fonts.ready.then(syncScrollers);
    }
    window.addEventListener('resize', queueSync);
    window.addEventListener('load', syncScrollers);
    if (window.ResizeObserver && document.body) {
      new ResizeObserver(queueSync).observe(document.body);
    }
    setTimeout(syncScrollers, 400);
    setTimeout(syncScrollers, 1500);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
