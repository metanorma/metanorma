# Ractor component audit — pass 7: metanorma's own lib scan

Re-scan of `lib/` after the earlier audit items were applied:

- **Thread.current slots (13 sites)**:
  - `lib/isodoc/liquid/liquid.rb` (i18n current)
  - `lib/metanorma/html/base_renderer.rb` (template cache)
  - `lib/metanorma/html/renderers/element_order_traversal.rb` (map cache)
  - `lib/metanorma/compile/ractor_seal.rb` ×8 (registry, liquid env,
    configuration, relaton logger config, generic config, flavor table,
    unicode-normalize regexps, asciidoctor logger)
- **`Ractor.current == Ractor.main` branches (23 sites)**:
  - 18 in `lib/metanorma/compile/ractor_seal.rb` (the seal prepends)
  - 2 in `element_order_traversal.rb`, 1 in `base_renderer.rb`, 1 in
    `lib/metanorma/core/gem_dirs.rb`, 1 in `ractor_state.rb`
  - → these are the ad-hoc per-Ractor branches to collapse into the one
    `Metanorma::RactorState` store.
- **Nokogiri**: 82 files reference Nokogiri (legacy HTML/Word stacks +
  cleanup/presentation stragglers) — legacy.
- **lazy memo ivars**: top files — `document/sts/transformer/base.rb` (15),
  `document/site_model/spa_serializer.rb` (12),
  `document/sts/html_renderer/ruby.rb` (8), `mirror.rb` (6),
  `html/base_renderer.rb` (6), `document/collection/pipeline.rb` (6),
  `collection/renderer/svg.rb` (6), `converter/ref_queue.rb` (4),
  `collection/xrefprocess/xrefprocess.rb` (4), `anchor_ranges.rb` (3) …
  (these are instance memos unless proven class-level; the class-level ones
  are the Ractor blockers to fix via RactorState).
- **class vars**: `isodoc/gem_tasks.rb @@css_list` (build), and
  `metanorma/util/fontist_helper.rb @@updated_formulas_repo` (runtime).

Pass log: written pass 7 (audited pass 6); next read-and-audit.
