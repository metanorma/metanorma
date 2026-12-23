# Metanorma Ractor / parallelism plan

Status: final (pass 5 audited)
Scope: make a metanorma compile run fully in non-main Ractors, parallel across
cores with minimal memory footprint and maximum throughput.

## 0. Non-goals

- No parallelism inside a single document's transformation passes (later, if
  needed; document-level parallelism first).
- No shared mutable caches between Ractors.
- No output-format changes.

## 1. Goal and success criteria

- `metanorma site generate` and `metanorma compile` run document compiles in
  worker Ractors (fractor pool): all cores busy, one shared immutable world,
  per-Ractor local state, no shared mutable state.
- Measurable success:
  - a compile in one Ractor ends with `errors: []`;
  - wall time for a corpus scales ~linearly to N workers (documents are
    independent; only boot/seal and final site assembly are serial);
  - peak RSS = shared world + N x per-document working set (no duplication);
  - output equal 1 vs N workers (normalized for random ids).

## 2. Compile pipeline and cost centres

Per document (generic flavor, HTML):

1. Read the .adoc; Asciidoctor parses, the metanorma converter walks the AST
   and builds the semantic XML (Moxml/leptris builder).
2. makexml: assemble XML text, text cleanup, parse into a Moxml document, run
   the cleanup passes (DOM mutation), validate.
3. Presentation XML transforms (l10n, autonum, xref, terms, ...).
4. Outputs: HTML (DocumentHtmlConverter / BaseRenderer), DOCX (Uniword),
   PDF (separate engine), MKO/JSON.
5. Serialize and write output files.

Big allocations: Asciidoctor AST, Moxml trees, whole-document XML strings
(several copies during assembly/cleanup), renderer buffers, parsed Liquid
templates, model mapping caches.

## 3. Execution model and lifecycle

1. **Boot (main Ractor)**: load all gems and ALL flavors the site needs
   (FlavorLoader otherwise lazy-requires a flavor gem on first use), force
   autoloads the compile path uses (a worker must never autoload: the class
   body would run there), populate registries.
2. **Publish (main, once)**: `RactorSeal.seal!` deep-freezes the read-only
   world (`Ractor.make_shareable`), asserts shareability.
3. **Fork**: spawn fractor worker Ractors (one per core; main coordinates).
4. **Work**: workers get plain-data work items (paths, options), read/write
   their own files; per-Ractor state lives in Ractor-local storage.
5. **Worker lifecycle**: long-lived (amortise boot). Per-job compile state
   resets each document; only bounded pure caches persist in a worker.

**GVL note**: threads in one Ractor share its GVL — they do NOT run in
parallel. Only separate Ractors use separate cores. The in-process
`Metanorma::Util::WorkersPool` thread pool gives no parallelism inside a
worker: sequential in the worker, or dispatch output jobs to the fractor pool.

**Ractor messages** (Ruby 4): a `Ractor::Port` is created by the receiving
Ractor; any Ractor may `send` to it. Shareable, deeply frozen plain data
(symbol/numeric/frozen string/hash/array) is passed by reference; an
unfrozen payload is allowed but copied (serialised) — avoid. Prefer file
paths to document strings; never send live Moxml nodes or stateful objects.

## 4. State classification and the Ractor contract

| class | treatment |
|---|---|
| A read-only (loaded at boot, never written again) | shared, frozen: `Ractor.make_shareable` at publish |
| B lazy cache / memo (write once on first use, pure) | per-Ractor local state (uniform per-Ractor store) |
| C per-compile mutable state | per-Ractor isolated copy from A descriptors |
| D document data | inside one Ractor, never crosses |
| E stateful heavy engines | service Ractor + Ractor::Port/queue, or A/B |

Contract for every gem in the stack:
- `MyGem.publish_ractor_state!` (main, after load, before workers) — deep-freeze
  all read-only state, assert `Ractor.shareable?`.
- Workers: read shared snapshots; keep caches/local state per-Ractor; never
  write class/module ivars.
- Message payloads: plain shareable data only.
- No `Ractor.current == Ractor.main` call-site branches; no ad-hoc
  Thread.current slots; never freeze an object with hidden lazy memos.
- Conformance: every gem ships a spec calling its public API in `Ractor.new`.

### State inventory metanorma (from the probe walk)

A (share): Asciidoctor converter/extension registries + processor configs +
SafeMode/logger tables + DEFAULT_ATTRIBUTES; Metanorma/IsoDoc/Relaton::Render/
Liquid/UUIDTools namespace constant tables, log messages, Severity::LEVELS,
UnicodeNormalize regex sources; flavor descriptors, converter/extension
snapshots, processor classes; HTML renderer dispatch registries; Theme dirs +
THEMES_DIR/TEMPLATES_ROOT/LOGO_DIR; versioned modules; Mirror registries;
GemDirs; taste/rhoella published state.

B (per-Ractor cache): `Utils.ns` XPath cache; `PUBID_PARSE_MEMO`;
`HTMLEntitiesEncoderCache` (to be replaced by our own); `TEMPLATE_CACHE`;
`ElementOrderTraversal` map; `I18n.pack_tags`; SourceHighlighter catalog
(semalume#70); random-UUID entropy pool; UnicodeNormalize regex memo; lutaml
transform/resolve/arity caches.

C (per-Ractor copy): `Metanorma::Registry` singleton; `Metanorma.configuration`;
`Generic::Configuration`; `Liquid::Environment`; relaton logger config;
`I18n::Liquid.current`; `seed_flavors!` flag / per-Ractor flavors registry.

D: document trees, options, converter state.

### Per-gem contract compliance

| gem | publish | conformance | notes |
|---|---|---|---|
| metanorma-taste | `TasteRegister.publish_ractor_state!` | — | shipped |
| rhoella | `Rhoella.publish_ractor_state!` | — | shipped |
| lutaml | per-Ractor caches (0.12.31-37) | — | #1800, #1798 open |
| moxml | RactorLocal per-Ractor state | — | #745 fixed |
| leptris | Ractor-local scratch (1.10.9.1) | — | segfault #2422 |
| semalume | — | — | #70 Catalog |
| relaton | — | — | #866 Registry |
| kaleidl / ceradoc-ruby / fontist / pubid | — | — | Ractor pass due |
| metanorma | `RactorSeal.seal!` | compile-in-Ractor spec | in progress |

## 5. Parallelism architecture

- **Unit**: one document compile per job. fractor queue gives dynamic load
  balance; stragglers re-balanced naturally.
- **Outputs**: after presentation XML is written, per-format output jobs
  (html / docx / ...) are independent — post to the same pool; don't run
  in-Ractor threads. Tradeoff: another job rereads the presentation XML from
  disk vs recomputing; for small docs keep sequential.
- **Collections**: documents reference each other — build the dependency DAG
  (independent docs parallel, then aggregate).
- **Memory-aware dispatch**: weight jobs by source size; cap the sum of
  running weights <= memory budget.
- **Workers**: one Ractor per core; main coordinates (does not compile).
- **Services (E)**: stateful heavy engines via `Ractor::Port` request/reply;
  batch; pool for throughput.
- **Data transfer**: pass file paths, not document strings.
- **Integration point**: `site generate` / CLI document loop becomes a fractor
  pool; `Compile#compile` stays the unit called inside a worker.
- **Warm-up**: send a small doc first per worker to populate lazy caches.

## 6. Memory footprint plan

- One copy of the immutable world shared by all Ractors.
- Eliminate per-Ractor duplication of large tables (semalume catalog, lutaml
  mappings, theme data) — loaded-once data must be shareable.
- Per-Ractor caches small and bounded.
- Trim whole-document string copies in assembly/cleanup.
- GC/allocator: measure per-Ractor heap behaviour with `GC.stat` per worker;
  tune `RUBY_GC_*`; glibc `MALLOC_ARENA_MAX` on Linux.
- Send paths, not buffers; each worker writes its own output files.
- Per-Ractor temp dirs; no `Dir.chdir`, no ENV writes.
- Measure peak RSS vs worker count; assert ~ N x doc set + shared world.

## 7. Performance plan

- Benchmark corpus (small/medium/large standards); wall 1..N workers;
  per-stage timings (parse, cleanup, presentation, render).
- Identify serial phases (boot/seal, site assembly) — Amdahl.
- Hot paths: Asciidoctor parse, cleanup DOM, presentation XML, HTML render.
- No shared mutexes on hot paths (per-Ractor state).
- Memoise reused work (pubid parse, ns rewrite, element-order maps, templates).
- Output parallelism via pool jobs; avoid nested thread pools.
- Tail latency: dynamic scheduling; split the largest docs if needed.

## 8. Correctness and determinism

- Output equal 1 vs N workers (disable/normalize generated ids).
- Logs/diagnostics: per-worker buffers merged in main; no interleaved writes.
- Worker crash/timeout: fractor reaps; a dead worker must not wedge the job.
- Errors returned as data (`c.errors`).
- No cross-Ractor mutation: isolation + conformance specs.

## 9. Ecosystem audit / blockers

- leptris: intermittent `fast_element_xml` segfault (#2422); 1.10.9.1 native
  fixes landed.
- lutaml: `custom_method_arity` class-ivar cache (#1800); main-only serializer
  entries invisible to workers (#1798).
- relaton: `Db::Registry` Singleton mutex (#866).
- semalume: Catalog lazy memos (#70) — snapshot / per-Ractor / service.
- metanorma: remaining Nokogiri sites (l10n_prep, cleanup paths), htmlentities
  (own implementation), per-Ractor state partly ad-hoc, `Dir.chdir` in
  collection code.
- Probe status: semantic XML, presentation XML, HTML rendering reached in one
  Ractor; current walls: leptris segfault (intermittent), lutaml#1800, and
  remaining metanorma-side ractor walls.

## 10. Roadmap, gates, rollout

1. Probe: compile in one Ractor ends with `errors: []`.
2. Resolve leptris segfault (minimal repro -> fix).
3. Unify metanorma per-Ractor state; classify all state (inventory).
4. Upstream contract per gem: publish_ractor_state! + conformance specs.
5. fractor `site generate` worker pool; jobs; DAG; memory-aware dispatch.
6. Measurement: scaling, memory, tail latency; tune.
7. CI gates: compile-in-Ractor spec + conformance per gem.
8. Rollout: opt-in (`METANORMA_RACTOR_WORKERS=N`); default 0 (single-process);
   compare outputs; then default on.

### Definition of done for a Ractorizing PR (metanorma)

- no `Ractor.current == Ractor.main` branches added (except inside RactorSeal
  prepends); no new Thread.current state;
- state classified A/B/C/D and put in the inventory;
- spec: the touched API runs inside `Ractor.new`; compile-in-Ractor gate passes;
- conformance for upstream gems: their own spec + publish_ractor_state!.

### Agent verification checklist (run before claiming done)

- `grep -rn "Ractor.current == Ractor.main" lib` → only ractor_seal.rb;
- `grep -rn "Thread.current\[" lib` → only per-Ractor slots (same API in
  RactorState), none ad hoc;
- `Ractor.shareable?` true for every published object;
- probe compile in a Ractor: `errors: []`.

## 11. Measurement plan

- Corpus of real standards (small/medium/large).
- Metrics: wall per doc and total; CPU utilization; peak RSS; `GC.stat`
  per worker; queue wait/tail; message volume.
- Baseline: today's single-process compile; then 1/2/4/8 workers.

## 12. Open questions

- Output jobs as pool tasks (reread presentation XML) vs sequential in a
  worker — measure both on the corpus.
- Semalume catalog: shareable snapshot vs per-Ractor (pending semalume#70).
- fractor API details for weighted jobs (memory-aware dispatch).
- Where the site-assembly phase itself is parallelisable (templates, asset
  copy, TOC) after documents finish.

## 13. PR sequence

1. metanorma#1913 — Moxml migration (Nokogiri out) — merge.
2. metanorma#1887 — Ractor seal + per-Ractor state — merge after probe passes.
3. metanorma compile-in-Ractor gate spec.
4. fractor `site generate` worker pool.

## 14. Audit log

- pass 1: initial skeleton.
- pass 2: parallelism architecture (GVL, granularity, output jobs), memory
  plan, performance plan, correctness, contract, E class.
- pass 3: success criteria; autoload hazard; worker lifecycle/reset;
  memory-aware dispatch; site-generate integration; measurement plan.
- pass 4: state inventory table; message semantics note; collection DAG;
  warm-up; rollout/fallback; probe status snapshot.
- pass 5: non-goals; per-gem contract compliance table; definition of done;
  agent verification checklist; output-artifact tradeoff; verified Ractor
  message-copy semantics; open questions; PR sequence; final review.
