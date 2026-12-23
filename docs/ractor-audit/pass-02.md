# Ractor component audit — pass 2: class variables (`@@`)

Scan: every `lib/**/*.rb` in the 179-gem closure (gems dir; moxml is
git-sourced from bundler/gems — scanned separately: no `@@`, 45 memo ivars,
RactorLocal present).

## Class-variable counts (closure)

`rdf(57) i18n(44) asciidoctor(32) uuidtools(19) tzinfo(16) drb(15)
activesupport(10) minitest(8) plurimath(7) sparql(7) mechanize(6) relaton(6)
bindata(5) algolia(4) excavate(4) liquid(4) rake-compiler-dock(4)
svg_conform(3) uri(3) json-ld(2) mini_portile2(2) csv(1) graphql(1) thor(1)`

## What the class vars are / findings

- **plurimath**: `@@symbols`, `@@parens`, `@@all_symbols`, `@@names` —
  lazily memoised class hashes building `Math::SymbolTable`s
  (`plurimath/utility.rb:164-206`, `math/function/nary.rb:151`). Non-shareable
  class-level state written on first use → **Ractor blocker** for formula
  rendering. Strategy: B (upstream Ractor support) or own tables.
- **svg_conform**: `@@cache` in `svg_conform/profiles.rb:7` — class-level
  profile cache, cleared/mutated (`@@cache[profile_name] = profile`).
  → **Ractor blocker**. Strategy: B / upstream.
- **tzinfo**: `@@instance` (data source singleton), `@@default_dst`,
  `@@default_mutex` — data-source singleton + mutex. Reached via
  `activesupport ← graphql-client ← relaton` (low compile relevance unless
  relaton GraphQL path runs).
- **i18n**: `@@backend`, `@@default_locale`, `@@available_locales` (and
  `@@plural_keys`) — global config; same chain (activesupport).
- **liquid**: `@@operators`, `@@method_literals` in `condition.rb` — static
  after load; the Environment class vars are already handled by
  `LiquidEnvironmentSeal`.
- **asciidoctor**: 32 class vars —
  `Converter::DefaultFactory` `@@registry/@@catch_all/@@mutex` (handled by
  `ConverterFactorySeal` prepend), `Extensions` `@@rx_cache` (handled by
  `InlineMacroProcessorSeal`), and `SyntaxHighlighter` `@@registry` /
  rouge/pygments `@@stylesheet_cache`/`@@base_style_cache` (NOT covered by
  the namespace-constant seal: `seal_namespace_constants!` walks constants,
  not class vars; metanorma uses `NullSyntaxHighlighterFactory`, so not
  expected on the compile path — verify).
- **uuidtools**: 19 class vars including `@@last_timestamp`, `@@last_node_id`,
  `@@last_clock_sequence`, `@@state_file`, `@@mutex` — stateful v1 UUID
  generator. Must be **replaced** (own random/stable UUIDs).
- **activesupport**, **drb**, **minitest** (dev), **sparql**, **mechanize**,
  **relaton**, **bindata**, **algolia**, **excavate**, **rake-compiler-dock**
  (build), **json-ld**, **mini_portile2**, **csv**, **graphql**, **thor**,
  **uri** — lower relevance/occurrence; uri/csv are stdlib-like.

## Parent map (who pulls the risky ones)

activesupport+i18n+tzinfo+drb ← graphql-client/relaton;
rdf ← unitsdb ← unitsml; plurimath ← html2doc; liquid ← lutaml+relaton;
thor ← many; canon ← lutaml; fontisan ← fontist; omnizip ← excavate ←
fontist; bindata ← cabriolet/emf/fontisan/omnizip/png_conform/unibuf.

Pass log: written pass 2 (after auditing pass 1); next read-and-audit.
