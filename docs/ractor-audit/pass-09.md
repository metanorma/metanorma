# Ractor component audit — pass 9: stdlib and ecosystem gems

## stdlib (Ruby 4.0.7)

- **singleton**: `@singleton__instance__` and `@singleton__mutex__` class
  instance variables (`singleton.rb:128`) — `Registry.instance` in a worker
  raises (seen with `Relaton::Db::Registry`, relaton#866). Any `include
  Singleton` class read from a worker is a blocker: give a per-Ractor
  instance or publish a shareable snapshot.
- **unicode_normalize**: `REGEXP_D/C/K` compiled regex constants + memo
  hashes (`normalize.rb:29`) — sealed regex source strings + per-Ractor
  regex memo in `RactorSeal` (check).
- **timeout**: watcher `Thread.new` + `Queue` per `Timeout.timeout` —
  creates a thread in the calling Ractor; fine per-Ractor (worker has its
  own GVL); avoid in hot paths.
- **logger**: per-Ractor logger instances (worker logger via
  `LoggerManagerSeal`).
- **strscan, json, bigdecimal, io-console, nkf, prism, racc, fiddle,
  strscan, thread_safe**: native/stdlib compiled — treated in pass 5.

## Ecosystem outside the bundle lock

- metanorma-cli (driver / `site generate` loop — the fractor integration
  point), fractor 0.1.12 (worker pool; `Thread::Queue` main-side queue),
  metanorma-taste 1.1.46 (`TasteRegister.publish_ractor_state!`),
  rhoella 0.3.71 (`publish_ractor_state!`), rhoella-cldr (data),
  semalume 0.1.22 (catalog #70), kaleidl 0.1.24 (verify),
  ceradoc-ruby (no Ractor pass yet), parsanol 1.8.20.6 (Ruby 4.1 update),
  pubid 2.0.87 (class-level memo), relaton 3.1.59 (#866).
- Contract: each implements `publish_ractor_state!` + a conformance spec
  (calls its API in `Ractor.new`).

Pass log: written pass 9 (audited pass 8); next read-and-audit.
