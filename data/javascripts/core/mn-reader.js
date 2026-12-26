// MetanormaReader — global namespace, event bus, settings
window.MetanormaReader = (function() {
  var listeners = {};

  function on(event, fn) {
    if (!listeners[event]) listeners[event] = [];
    listeners[event].push(fn);
  }

  function off(event, fn) {
    if (!listeners[event]) return;
    listeners[event] = listeners[event].filter(function(f) { return f !== fn; });
  }

  function emit(event, data) {
    if (!listeners[event]) return;
    listeners[event].forEach(function(fn) { try { fn(data); } catch(e) {} });
  }

  function getSetting(key, fallback) {
    try {
      var val = localStorage.getItem(key);
      return val !== null ? val : fallback;
    } catch (e) { return fallback; }
  }

  function setSetting(key, value) {
    try { localStorage.setItem(key, value); } catch (e) {}
  }

  // Server-rendered i18n strings ride in data-* attributes (the
  // document i18n table decides the language). `{{ var }}` tokens are
  // interpolated here, so components never hardcode chrome text.
  function i18nAttribute(el, name, fallback, vars) {
    var tpl = (el && el.getAttribute(name)) || fallback;
    return tpl.replace(/\{\{\s*(\w+)\s*\}\}/g, function(_, key) {
      return vars && vars[key] !== undefined ? vars[key] : '';
    });
  }

  // Reader chrome label from the document i18n table (window.MN_LABELS,
  // emitted by document.html.liquid), with the English literal fallback.
  function label(key, fallback) {
    var map = window.MN_LABELS;
    var value = map ? map[key] : undefined;
    return typeof value === 'string' && value ? value : fallback;
  }

  return {
    on: on,
    off: off,
    emit: emit,
    getSetting: getSetting,
    setSetting: setSetting,
    i18nAttribute: i18nAttribute,
    label: label
  };
})();
