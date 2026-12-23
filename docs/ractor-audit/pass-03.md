# Ractor component audit — pass 3: class-level lazy memo ivars

Heuristic scan: closure gem `lib/**/*.rb`; a `@ivar ||=` within 60 lines
after a `def self.` (or `def Mod.`) method counts as a class-level memo
(candidate Ractor blocker: written from a worker would raise; reading the
main Ractor's copy raises unless shareable). Instance memos inside ordinary
instance methods are per-object — fine inside a Ractor — and are excluded
here. Verified counts are heuristic; top entries confirmed below.

## Class-level memo candidates (top)

`pubid(196) graphql(41) lutaml(39) fontist(38) activesupport(23) relaton(20)
ffi(14) canon(12) omml(8) mechanize(8) faraday(7) reline(7)
concurrent-ruby(6) postsvg(6) uniword(6) omnizip(6) metanorma-taste(6)
rdf(5) yeptris(5) json-ld(5) i18n(5) liquid(4) semalume(4) memo_wise(4)
rubyzip(3) parsanol(3) sawyer(3) octokit(3) plurimath(3) thor(3) unitsml(3)
lutaml-store(3) emf(3) ferrum(3) leptris(3) cabriolet(2) racc(2) socksify(2)
sparql(2) ...`

## Confirmed / notable

- **pubid** — many flavor modules compute `@identifier_types` / `@by_short`
  in `def self.` (e.g. `adobe.rb:27`, `amca.rb:26`) — class-level lazy memos.
  In a worker the first call would write; main's copy is unshareable. Needs
  B/upstream treatment.
- **lutaml** — 39 class-level memos (document_builder `@default_registry`,
  entity_types `@all/@by_symbol`, grammar `@version`...) — mostly fixed
  upstream (0.12.31–37) by per-Ractor caches; #1800 open.
- **fontist** — 38 class-level memos (`@collection`, `@memo_cache`,
  `@system_font_paths`...) — boot phase / service.
- **activesupport** — 23 (`@compiled` callbacks, `@_config`...) via
  graphql-client.
- **relaton** — 20 (`@items`, `@pubid`, `@algolia_index`, `@agent`...) —
  #866 plus per-Ractor registries.
- **leptris** — `document.rb:322 @node`, `native_layer.rb:79 @native_cache`
  — verify (leptris has own Ractor support; check whether main-only).
- **semalume** — `cache.rb:113 @index`, `catalog.rb:113 @languages`,
  `compiler.rb:28 @vocabulary` — matches #70.
- **plurimath** — 3 class memos (`@descendants` etc.) — plus the class vars
  from pass 2.
- **omml**, **unitsml**, **yeptris**, **parsanol**, **uniword**,
  **metanorma-taste** (taste_register `@transformer_specs` — covered by
  TasteRegister publish), **memo_wise**, **json-ld**, **rdf**, **i18n**.

Pass log: written pass 3 (after auditing pass 2); next read-and-audit.
