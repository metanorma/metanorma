# Ractor gem plan: ours vs replace vs seal

Decision rule for every gem in the 179-gem runtime closure:

- **A — ours (59 gems)**: our orgs (metanorma, lutaml, relaton, pubid,
  unitsml, plurimath, rhoella, fontist, semalume, kaleidl, glossarist,
  claricle, leptris, parsanol, omnizip, moxml) → we make them Ractor-friendly
  directly (contract: `publish_ractor_state!` / per-Ractor / service /
  conformance spec). No waiting on outside maintainers.
- **B — replace / drop (small or legacy)**: reimplement inside metanorma and
  remove the dependency.
- **C — large external (120 gems)**: cannot replace yet → **seal like
  Asciidoctor** (frozen shareable snapshot + worker accessors).
- We do **not** use Asciidoctor SyntaxHighlighter → its class vars
  (`@@registry`, rouge/pygments caches) are not part of the seal; metanorma
  always installs `NullSyntaxHighlighterFactory`.

## A. Our gems (make Ractor-friendly)

| org | gems | Ractor action | status |
|---|---|---|---|
| lutaml | lutaml, moxml, lutaml-hal, lutaml-store, canon, unibuf, oasis-etm | per-Ractor caches (done 0.12.31-37), RactorLocal (moxml); open: #1800 `custom_method_arity`, #1798 main-only serializers | issues open |
| leptris | leptris, yeptris (+teptris) | native Ractor-safe; per-Ractor scratch (1.10.9.1); #2422 segfault | fix pending |
| relaton | relaton, ieee-idams, loc_marc, loc_mods, w3c_api | `publish_ractor_state!`; #866 `Db::Registry` Singleton mutex | issue open |
| pubid | pubid | class-level memo ivars (`@identifier_types` …) → per-Ractor or frozen snapshot | due |
| unitsml | unitsml, unitsdb, unitsdb-locale, asciiunits | data tables shareable snapshot; per-Ractor caches | due |
| plurimath | plurimath, amath, latexmath, mml, omml, openmath, plane1converter, umath | class vars `@@symbols/@@parens/@@all_symbols/@@names`; class memos `@descendants`; verify native (amath/latexmath/umath) | due |
| rhoella | rhoella, rhoella-cldr | `publish_ractor_state!` shipped | ok |
| fontist | fontist, fontisan | boot-phase font install / service; 38 class memos; thread pool | due |
| semalume | semalume | Catalog lazy memos (#70) — snapshot or service | issue open |
| kaleidl | kaleidl | conformance spec (native verify) | due |
| glossarist | glossarist, tbx | per-ractor memos | due |
| claricle | emf, emfsvg, lens_core, libpng, png_conform, postscript, postsvg, svg_conform | svg_conform `@@cache`; others verify | due |
| metanorma | metanorma, metanorma-taste, fractor, cnccs, gb-agencies, isoics, mn2pdf, niso-jats, rfcxml, sts, uniword, vectory, html2doc(legacy) | seal + `RactorState`; taste `publish_ractor_state!` ok; uniword 6 class memos; vectory per-ractor | in progress |
| parsanol | parsanol | conformance; Ruby 4.1 update | due |
| omnizip | omnizip, cabriolet, excavate | per-ractor | verify |

## B. Replace / reimplement (get rid of)

| gem | why | replacement |
|---|---|---|
| **htmlentities** | global `HTML_ENTITIES` instance, per-call Encoder, instance caches, seal workaround | own `Metanorma::HtmlEntities`: frozen entity tables; pure `decode` / `encode(:basic, :named, :decimal, :hexadecimal)`; replace the 31 files using it; delete `htmlentities_patch.rb` + `seal_html_entities!` |
| **sterile** | lazy module ivars (`@codepoints_data`, `@html_entities_data`, `@smart_format_rules`, `@plain_format_rules`) | own smart-quote/format rules (we already override `smart_format_rules`); delete `lib/sterile/sterile.rb`, drop dependency |
| **uuidtools** | class vars `@@last_timestamp`, `@@last_node_id`, `@@last_clock_sequence`, `@@state_file`, `@@mutex` (stateful v1 generator) | own: `Metanorma::Utils.random_uuid` (exists, per-Ractor pool) + own `stable_uuid` (digest); drop dependency + UUIDTools seal |
| **nokogiri** | C ext not Ractor-safe | moxml (#1913, in progress) |
| **html2doc** | our gem but legacy Word-only conversion | delete with legacy IsoDoc Word stack (#1545/#1918/#1930) |
| **concurrent-ruby** | thread pools share one Ractor GVL (no parallelism) | replace `Concurrent::FixedThreadPool` in collection code with fractor/Ractor jobs; drop usage |
| `sassc-embedded` | dev-only live SCSS (production ships CSS) | no action |

Small pure data/helper gems we can absorb later if desired: roman-numerals,
japanese_calendar, isoics (ours), bcp47_spec, plist.

## C. Large external — seal like Asciidoctor

- **asciidoctor** — already sealed (`RactorSeal`: converter registry, extension
  groups, processor configs, SafeMode/logger, DEFAULT_ATTRIBUTES).
  **SyntaxHighlighter is not used** → do not seal its `@@registry` /
  rouge/pygments caches; metanorma installs `NullSyntaxHighlighterFactory`.
- **liquid** — per-Ractor `Liquid::Environment` (LiquidEnvironmentSeal) +
  template cache per-Ractor; class vars `@@operators`/`@@method_literals` are
  static after load.
- **activesupport / i18n / tzinfo** (via relaton → graphql-client) — seal
  their config singletons; low compile relevance (network chain).
- **rdf / json-ld / shacl / sparql** (via unitsdb) — seal data tables.
- **thor / faraday / sawyer / graphql / graphql-client / mechanize / ferrum /
  down / algolia** — CLI/network chain; seal or keep out of workers.
- **addressable / mime-types / marcel / crc / etc.** — small pure, leave.
- **ffi** — native bridge: verify `rb_ext_ractor_safe` (used by leptris via
  FFI).

Seal recipe (Asciidoctor pattern):
1. Identify load-time state (constants *and* class vars — class vars need a
   worker accessor prepend; `seal_namespace_constants!` only walks constants).
2. Warm any lazy memo before freezing; never freeze objects with pending lazy
   memos.
3. `Ractor.make_shareable` the snapshot; assert `Ractor.shareable?`.
4. Prepend worker-side readers (main delegates to `super`).
5. Add a conformance spec: call the API inside `Ractor.new`.

## Work sequence

1. **Replace small (B) now**: htmlentities → own codec; sterile → own rules;
   uuidtools → own UUIDs; drop html2doc with legacy stack; replace
   concurrent-ruby pools; finish nokogiri (#1913).
2. **Our gems (A)**: land open fixes (lutaml #1800/#1798, relaton #866,
   semalume #70); add per-Ractor/immutable fixes for pubid, plurimath,
   svg_conform, unitsml, uniword, omnizip; fontist boot-phase; kaleidl /
   ceradoc / yeptris / parsanol conformance specs.
3. **Seal large external (C)**: liquid (done), activesupport/i18n/tzinfo, rdf
   family, network chain; skip SyntaxHighlighter.
4. **Gate**: compile-in-Ractor spec (`errors: []`) + per-gem conformance in
   CI; measure scaling / memory.

## Counts

closure 179 = ours 59 + external 120. External = sealed (C) or small-replaced
(B). Ours (A) are made Ractor-friendly directly.
