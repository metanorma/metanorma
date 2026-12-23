# Ractor architecture audit: components, findings, parallelization strategy

Companion to `ractor-parallelism-plan.md`. Audit of the dependency surface of
a metanorma compile, the Ractor/parallelism finding for each component, and
the strategy to apply.

Strategies (from the plan):

- **A** shareable snapshot — loaded once, deep-frozen, shared by all Ractors
- **B** per-Ractor state — lazily built inside each Ractor (Ractor-local store)
- **C** per-Ractor copy — stateful singleton rebuilt from published descriptors
- **E** service / queue — state stays in one Ractor (or external process),
  reached by `Ractor::Port` request/reply
- **R** replace / remove — legacy or structurally Ractor-hostile

## Summary by strategy

- **A**: asciidoctor registries; metanorma-taste; rhoella; i18n tables;
  theme/renderer dispatch tables; lutaml model metadata; flavor descriptors;
  GemDirs; published rhoella/taste state.
- **B**: moxml/leptris/lutaml caches; liquid per-Ractor environment + template
  cache; ns/pubid/element-order/pack_tags/encoder caches; plurimath symbol
  tables; semalume catalog (pending #70); glossarist; svg_conform profiles.
- **C**: Metanorma::Registry; Metanorma.configuration; Generic::Configuration;
  Relaton logger config; I18n::Liquid.current; per-Ractor flavors registry.
- **E**: mn2pdf (external process); fontist font install (boot phase / service);
  optional semalume service Ractor (queue/port); fractor worker pool.
- **R**: nokogiri (→ moxml, in progress); htmlentities (own); html2doc (legacy
  Word); uuidtools (own random/stable uuid); concurrent-ruby (thread pools);
  legacy isodoc HTML/Word stacks.

## Component audit

### XML / document model

| component | role | finding | strategy | status |
|---|---|---|---|---|
| moxml | XML adapter layer | RactorLocal per-Ractor state; #745 fixed 0.6.63 | B | ok |
| leptris | native XML lib | child-klass map fixed; scratch ractor-local 1.10.9.1; intermittent `fast_element_xml` segfault (#2422) | B + upstream fix | open |
| lutaml | model / (de)serialization | per-Ractor caches 0.12.31–37; #1800 `custom_method_arity` class-ivar; #1798 main-only serializers invisible to workers | B / A | issues open |
| nokogiri | legacy XML C ext | not Ractor-safe at all (Ractor::UnsafeError) | **R**: → moxml (#1913) | in progress |
| yeptris / teptris | YAML/JSON, TOML native | no Ractor pass yet | B/native audit | due |

### Parsing / conversion

| component | role | finding | strategy | status |
|---|---|---|---|---|
| asciidoctor | AsciiDoc parse | global registries (converter, extensions, logger, SafeMode, DEFAULT_ATTRIBUTES); class/module state | A (sealed) | ok |
| liquid | templates | `@@operators`, `@@method_literals` class vars; global `Environment`; 13 lazy ivars | B per-Ractor Environment + template cache | sealed |
| parsanol | parser runtime | per-call grammar registration (IEEE pubid) | B per-Ractor | Ruby 4.1 update pending |
| pubid | docidentifier parse | lazy registry, per-flavor grammars | B (memo per-Ractor) | conformance due |
| plurimath | math formulas | class vars `@@symbols`, `@@parens`, `@@all_s...` lazily memoised | B / upstream | issue due |
| mml | MathML parser | 1 lazy ivar | B | ok |
| crass | CSS parser | pure | — | ok |
| sterile | smart quotes / transliteration | lazy module ivars `@codepoints_data`, `@html_entities_data`, `@smart_format_rules`, `@plain_format_rules` | B per-Ractor; candidate for own rules | candidate |
| addressable | URI templates | per-instance lazy ivars | per-Ractor fine | ok |
| japanese_calendar, isoics | data helpers | pure | — | ok |

### Data / registry / i18n / biblio

| component | role | finding | strategy | status |
|---|---|---|---|---|
| rhoella (+cldr) | i18n / Fluent | `Rhoella.publish_ractor_state!` shipped | A publish | ok |
| metanorma-taste | tastes/themes | `TasteRegister.publish_ractor_state!` shipped | A publish | ok |
| semalume | syntax highlighting | Catalog lazy memos (`@languages`, `@runtimes`, `@vocabulary_json`) — semalume#70 | A / B / E (queue service) | issue open |
| relaton | bibliography | `Relaton::Db::Registry` Singleton mutex — relaton#866 | A publish / upstream | issue open |
| glossarist | glossary | 8 lazy ivars | B | due |
| kaleidl | LADL labelling | pure-Ruby reference Ractor findings | conformance | due |
| ceradoc-ruby | doc parser suite | audit | — | due |
| sts | NISO STS | no class vars | per-Ractor | ok |
| isoics, japanese_calendar | small data | pure | — | ok |

### Rendering / output

| component | role | finding | strategy | status |
|---|---|---|---|---|
| metanorma HTML renderer | HTML output | renderer dispatch registries (`@render_registry`/`@inline_registry`), theme dirs/constants, template cache, element-order cache | A (registries/dirs) + B (caches) | fixed |
| uniword | DOCX output | separate gem | audit | due |
| mn2pdf | PDF conversion | external command (`Mn2pdf.convert`), own process | E (subprocess) | ok |
| fontist | font install/search | 63 lazy ivars, spinner thread, `~/.fontist` state | **boot phase** (install in main before fork) / E service | due |
| vectory | SVG / vector | capture helper spawns threads (0.8; 0.13.2 none) | B | ok |
| svg_conform | SVG validation | `@@cache` class var (profiles) | B / upstream | due |
| png_conform | PNG validation | 7 lazy ivars | B | due |
| html2doc | legacy HTML→Word | only legacy Word path | **R**: delete with legacy stack | legacy |
| unicode_normalize | stdlib normalization | mutable regex constants + memo | per-Ractor memo (sealed sources) | ok |

### Legacy to replace (the "htmlentities" class of problems)

| component | why it fails Ractors | replace with |
|---|---|---|
| **htmlentities** | shared `HTML_ENTITIES` instance; per-call `Encoder`; memoised caches on the instance; frozen by seal → `FrozenError`; prepend hook needed | own `Metanorma::HtmlEntities`: frozen entity tables + pure `decode`/`encode(:basic, :named, :decimal, :hexadecimal)` |
| **uuidtools** | class variables `@@last_timestamp`, `@@last_node_id`, `@@last_clock_sequence`, `@@state_file`, `@@mutex` (stateful v1 generator + mutex) | own: `Metanorma::Utils.random_uuid` (per-Ractor entropy pool, exists) + `stable_uuid` (digest) |
| **html2doc** | legacy Word-conversion only; ties to the frozen legacy Word stack | delete with legacy Word stack (#1545/#1918) |
| **nokogiri** | C extension not Ractor-safe at all | moxml (#1913) |
| **concurrent-ruby** | thread pools share one Ractor's GVL → no parallelism; `FixedThreadPool` in collection code | fractor / Ractor jobs |
| legacy IsoDoc HTML/Word stacks (`html_convert`, `html_function*`, `word_convert`, `word_function*`) | frozen parity reference; Nokogiri-laden | delete per #1545 / #1918 / #1930 |
| `sassc-embedded` | dev-only live SCSS; production ships precompiled CSS | n/a (not production) |
| **sterile** | lazy module ivars for entity/transliteration/format rules; we already override its `smart_format_rules` locally | own smart-quote/format rules (pure, frozen) |

## Notes

- `htmlentities` and `uuidtools` are small, pure-data components: replacing
  them with metanorma-owned code removes a whole class of hidden global state
  and the seal workarounds built around them (HTML_ENTITIES warm+freeze,
  the encoder-cache prepend).
- `liquid` is the remaining heavyweight global-state dependency after
  htmlentities; kept per-Ractor for now (Environment + template cache), a
  candidate for replacement later if its class vars bite in workers.
- Heavy stateful engines (fontist install, semalume catalog) should not be
  recreated per Ractor: run in the boot phase or behind a service Ractor.

---

# Deeper audit — 10 passes

Method: `Gemfile.lock` GEM-spec dependency graph (closure of metanorma's 43
runtime deps), then static scans of every closure gem's `lib/` for class
variables (`@@`), lazy ivar memos (`@x ||=`), `Thread.new/start`, mutexes,
native artifacts (`*.so/bundle/dll`, `ext/`), `Ractor` mentions; plus
`Dir.chdir` / `ENV[]=` / global vars; plus metanorma's own `lib/`.

## Pass 2 — full bundle inventory

- Gemfile.lock: **230 gems**; runtime closure: **179**; dev/test-only (~51)
  excluded (rspec*, rubocop*, guard*, vcr, webmock, timecop, pry, simplecov*,
  ...).
- Closure rings: XML/model (moxml, leptris, lutaml, nokogiri), parsing
  (asciidoctor, liquid, parsanol, pubid, plurimath, crass, addressable),
  i18n/data (rhoella, rhoella-cldr, glossarist, isoics, japanese_calendar),
  biblio (relaton, mechanize, algolia, ferrum, graphql-client, rdf*),
  fonts (fontist, fontisan, excavate, omnizip), validation (svg_conform,
  png_conform, sts), rendering (uniword, mn2pdf, semalume), numerics/units
  (plurimath, amath, asciiunits, unitsml, unitsdb, umath).

## Pass 3 — class variables across the closure

Gems with `@@`: `rdf(57) i18n(44) asciidoctor(32) uuidtools(19) tzinfo(16)
drb(15) activesupport(10) minitest(8) plurimath(7) sparql(7) mechanize(6)
relaton(6) bindata(5) algolia(4) excavate(4) liquid(4)
rake-compiler-dock(4) svg_conform(3) uri(3) json-ld(2) mini_portile2(2)
csv(1) graphql(1) thor(1)`.

New Ractor-hostile findings:
- **plurimath**: `@@symbols`, `@@parens`, `@@all_symbols`, `@@names` —
  lazily memoised class variables in the formula path → blocker (B or
  upstream).
- **svg_conform**: `@@cache` (profiles) → blocker (B or upstream).
- **tzinfo**: `@@instance`, `@@default_dst`, `@@default_mutex` → data-source
  singleton; via activesupport ← graphql-client ← relaton (low compile
  relevance unless graphql used).
- **i18n**: `@@backend`, `@@default_locale`, `@@available_locales` (global
  config; same chain via activesupport).
- **liquid**: `@@operators`, `@@method_literals` (static after load; sealed).
- **asciidoctor** (already sealed); **uuidtools** (replace).
- **relaton**(6), **mechanize**(6), **rdf**(57) — relaton/biblio chain.
- Parent map: activesupport+i18n+tzinfo+drb ← graphql-client/relaton;
  rdf ← unitsdb ← unitsml; plurimath ← html2doc; liquid ← lutaml+relaton;
  thor ← many; canon ← lutaml; fontisan ← fontist; omnizip ← excavate ←
  fontist; bindata ← cabriolet/emf/fontisan/omnizip/png_conform/unibuf.

## Pass 4 — lazy memo ivars

Top by count: `relaton(216) graphql(209) lutaml(181) pubid(149) uniword(121)
fontist(68) thor(54) activesupport(51) omnizip(36) glossarist(35)
parsanol(32) fontisan(31) mechanize(27) canon(26) bindata(25) unitsml(25)
ferrum(24) rdf(23) plurimath(21) svg_conform(20) yeptris(19) i18n(17)
asciidoctor(10) leptris(9) semalume(7)...`.

Instance-level memos are per-object (fine inside a Ractor). Module/class-level
memos are the blockers — confirmed: lutaml caches (fixed upstream), relaton
registries (issue), fontist, plurimath, svg_conform, pubid parse registry
(memoised per-Ractor), semalume catalog (#70), liquid environment.

## Pass 5 — threads / concurrency

Closure gems with `Thread.new/start`: `activesupport concurrent-ruby down drb
ferrum fontisan fontist fractor git lutaml lutaml-store minitest omnizip
parallel process_executer relaton sparql-client timeout webrick`.

Relevant to compile: fontist/fontisan (font install), relaton (fetch),
concurrent-ruby (collection `FixedThreadPool`), lutaml/lutaml-store,Timeout,
fractor (our pool). Thread pools inside a worker are useless (single GVL) —
boot phase or service Ractor.

## Pass 6 — native extensions

Native gems in closure: `amath bigdecimal brotli concurrent-ruby ffi fiddle
fontisan io-console json kaleidl latexmath leptris libpng lutaml nkf nokogiri
parsanol prism racc rhoella semalume sqlite3 strscan thread_safe umath
websocket-driver yeptris`.

Status: nokogiri NOT Ractor-safe (replace → moxml); leptris Ractor-safe after
1.10.9.1 (+ segfault #2422); semalume native fixed (#41); rhoella native
fixed; lutaml native lane returns NOT_HANDLED in workers (0.12.33+);
parsanol update for Ruby 4.1; kaleidl/fontisan/umath need verification.
Rule: a native ext used from a worker must `rb_ext_ractor_safe(true)` or fall
back to a pure-Ruby lane in workers.

## Pass 7 — process-global state (cwd, ENV, globals)

- metanorma: `document/collection/source_compiler.rb:201 Dir.chdir`;
  `fontist_helper.rb @@updated_formulas_repo`; `gem_tasks.rb @@css_list`
  (build only).
- gems: lutaml Dir.chdir ×2, fontist Dir.chdir + ENV write, canon ENV
  writes ×4, relaton ENV write.
- `Dir.chdir` is process-global → path-based APIs; ENV is read-only across
  Ractors → set before fork only.

## Pass 8 — metanorma's own lib scan

- 146 lazy memo ivars, 13 `Thread.current[...]` slots, 23
  `Ractor.current == Ractor.main` branches, class vars in fontist_helper +
  gem_tasks, Dir.chdir, 34 files referencing Nokogiri (legacy cleanup paths).
- Convert the ad-hoc branches to one uniform per-Ractor store
  (`Metanorma::RactorState`) and delete the legacy Nokogiri sites.

## Pass 9 — stdlib / ecosystem outside the bundle

- stdlib: unicode_normalize (mutable regex constants → sealed strings +
  per-Ractor memo), timeout (threads), singleton (Singleton mutex class var),
  logger — per-Ractor treatment.
- ecosystem: metanorma-cli, fractor, kaleidl, ceradoc-ruby, rhoella-cldr,
  semalume — each implements `publish_ractor_state!` / conformance.
- parsanol: Ruby 4.1 update in flight.

## Pass 10 — replace / issue decision list

- Replace now: htmlentities, uuidtools, html2doc, nokogiri (#1913),
  concurrent-ruby thread pools, sterile, legacy IsoDoc stacks.
- New upstream issues to file (family repos): plurimath `@@symbols`;
  svg_conform `@@cache`; fontist (lazy ivars + chdir + thread);
  tzinfo / i18n (via activesupport; low priority); lutaml Dir.chdir.
- Verify native Ractor-safety: kaleidl, fontisan, umath, stdlib natives.

## Pass 11 — consolidation / cross-check

- Re-checked the scan against the closure: 179 gems; classes/vars, memos,
  threads, native lists as above.
- Final strategy buckets unchanged (A/B/C/E/R); new blockers added:
  plurimath, svg_conform, fontist (boot-phase), tzinfo/i18n (low).
- No further gems from the closure are legacy (htmlentities, uuidtools,
  html2doc, nokogiri, concurrent-ruby, sterile) or structurally hostile.
