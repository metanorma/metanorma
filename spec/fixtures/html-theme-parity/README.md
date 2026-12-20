This fixture compares the bundled IEC theme with default (non-alt) legacy
isodoc HTML, using the real flavor model and the renderer's default theme.

Install frontend dependencies (`cd frontend && npm ci`), then run:

```
HTML_THEME_PARITY=1 bundle exec rspec spec/metanorma/html/renderer/visual_parity_spec.rb
```

The spec requires Node and Puppeteer's Chromium. `PUPPETEER_MODULE` accepts an
absolute module path for a session-local installation. `HTML_THEME_PARITY_OUTPUT`
saves both HTML outputs and computed-style comparison JSON. Without the opt-in,
the browser examples are reported as pending in the ordinary Ruby suite.

The comparison checks heading tags, text, inline emphasis and computed fonts,
sizes, weights, colours and vertical spacing at 1440×1000. JavaScript and remote
resources are disabled, so this measures declared font stacks with local font
fallbacks. A second check confirms the cover containers keep the same computed styles
with and without the theme's `extra_css`, and further checks confirm that the
dark, sepia and OLED reader themes keep their text colours. It does not establish glyph, cover,
responsive, print or dark-mode parity with legacy output, or visual review of
other flavors and tastes in issue #114.

ISO is not covered here: `metanorma-iso` supplies its own ISO theme, which
overrides the flat YAML file in this repository.
