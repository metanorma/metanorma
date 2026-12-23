# Ractor component audit — pass 6: process-global state (cwd / ENV / globals)

## `Dir.chdir`

- **metanorma** `lib/metanorma/document/collection/source_compiler.rb:201`
  — `Dir.chdir(source_root...)` — process-global cwd; must be removed
  (path-based APIs) before worker compiles.
- **lutaml** — `lib/tasks/performance_helpers.rb:42`,
  `lib/tasks/performance_comparator.rb:32` — Rake/bench tasks only, not runtime.
- **fontist** — `lib/fontist/import/google/font_database.rb:314` — import
  path (font install), not compile.

## ENV

- Earlier scan reported ENV writes in lutaml/fontist/canon/relaton — on
  re-check these were **comparisons (`==`)**, not assignments: no true
  `ENV[k] = v` assignments in metanorma or the checked gems.
- metanorma reads env (e.g. `ENV["METANORMA_RETENTION_PROBE"]`,
  `ENV["CI"]` in gem_tasks): read-only, safe across Ractors.

## Global variables

- No `$global` state found in metanorma lib (only SCSS `$vars` in styles);
  the earlier `$` hits were stylesheets.

## Class vars in metanorma lib

- `@@css_list` (`lib/isodoc/gem_tasks.rb`) — build-time task state only.
- `@@updated_formulas_repo` (`lib/metanorma/util/fontist_helper.rb`) —
  **runtime global state** in the font helper → must move to per-Ractor /
  boot-phase (fontist is boot-phase anyway).

## Outcome

- True process-global blockers: metanorma `Dir.chdir` in the collection
  source compiler; `@@updated_formulas_repo`; per-Ractor class/file state
  still handled case-by-case.
- No ENV writes.

Pass log: written pass 6 (audited pass 5, corrected ENV finding); next
read-and-audit.
