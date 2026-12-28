// Code copy: copy button on sourcecode blocks
(function() {
  var R = window.MetanormaReader;
  document.querySelectorAll('.sourcecode pre').forEach(function(pre) {
    var wrapper = pre.parentElement;
    if (!wrapper) return;

    var btn = document.createElement('button');
    btn.className = 'code-copy-btn';
    btn.textContent = R.label('copy', 'Copy');
    btn.setAttribute('aria-label', R.label('copy_code', 'Copy code to clipboard'));

    btn.addEventListener('click', function() {
      var text = pre.textContent || pre.innerText;
      var done = function() {
        btn.textContent = R.label('copied', 'Copied!');
        btn.classList.add('copied');
        setTimeout(function() { btn.textContent = R.label('copy', 'Copy'); btn.classList.remove('copied'); }, 2000);
      };

      if (navigator.clipboard) {
        navigator.clipboard.writeText(text).then(done);
      } else {
        var ta = document.createElement('textarea');
        ta.value = text;
        ta.style.cssText = 'position:fixed;opacity:0';
        document.body.appendChild(ta);
        ta.select();
        document.execCommand('copy');
        document.body.removeChild(ta);
        done();
      }
    });

    wrapper.appendChild(btn);
  });
})();
