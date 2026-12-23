# Ractor component audit — pass 10: consolidation, decisions, verification

Cross-check of passes 1–9 and the decisions they imply.

## Replace now (legacy / structurally Ractor-hostile)

1. **htmlentities** — shared `HTML_ENTITIES` instance, per-call `Encoder`,
   instance caches, seal workaround → own `Metanorma::HtmlEntities` (frozen
   tables, pure decode/encode).
2. **uuidtools** — class vars (`@@last_timestamp`, `@@last_node_id`,
   `@@last_clock_sequence`, `@@state_file`, `@@mutex`) → own
   `Metanorma::Utils.random_uuid` (exists) + `stable_uuid` (digest).
3. **html2doc** — legacy Word conversion only → delete with legacy stack.
4. **nokogiri** — not Ractor-safe → moxml (#1913).
5. **concurrent-ruby** thread pools (collection `FixedThreadPool`) →
   fractor/Ractor jobs.
6. **sterile** — lazy module ivars → own smart-quote rules (already override
   `smart_format_rules`).
7. **legacy IsoDoc HTML/Word stacks** — delete (#1545/#1918/#1930).
8. `sassc-embedded` dev-only — no action.

## Upstream issues / fixes (family repos)

- **plurimath**: class vars `@@symbols/@@parens/@@all_symbols/@@names`;
  class-level memos `@descendants` → Ractor-safe or per-Ractor.
- **svg_conform**: `@@cache` profiles → per-Ractor/upstream.
- **fontist**: 38 class-level memos + thread pool + chdir → boot-phase or
  service.
- **tzinfo / i18n**: class-var config singletons (via activesupport) — low
  priority.
- **liquid**: `@@operators/@@method_literals` (static, sealed today);
  Environment per-Ractor.
- **leptris**: #2422 (segfault).
- **lutaml**: #1800, #1798.
- **relaton**: #866.
- **semalume**: #70.
- **pubid**: class-level lazy memos (`@identifier_types` etc.) → per-Ractor
  conformance.

## Verify (native Ractor-safety / conformance)

- kaleidl, amath, latexmath, umath (no Ractor awareness seen).
- stdlib native: json, strscan, bigdecimal, racc, io-console, nkf, prism,
  fiddle, thread_safe.
- parsanol Ruby 4.1 update.

## Meta findings

- The wire-up from the actual bundled gem dirs (`Gem.loaded_specs` paths)
  matters: earlier scans picked pure-Ruby variants; corrected in pass 5.
- ENV "writes" were comparisons — no ENV assignment in metanorma/gems.
- Heuristic false positives: leptris memo hits (instance-level) — erratum in
  pass 4.
- Substring counts like "sts:198" are noisy; relevance map in pass 8 is
  indicative.

Pass log: written pass 10 (audited pass 9); final read done.
