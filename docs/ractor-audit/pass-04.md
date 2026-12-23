# Ractor component audit — pass 4: threads / queues (+ pass-3 erratum)

## Erratum to pass 3

The pass-3 heuristic flagged **leptris** (`document.rb:322 @node`,
`native_layer.rb:79 @native_cache`). Both are instance-level (`@node ||=` is
inside an instance method at document.rb:370; `def native_cache` is an
instance method at native_layer.rb:104). **Not class-level** — remove leptris
from the confirmed class-level memo list.

Verified real class-level memo: **pubid** `self.identifier_types` →
`@identifier_types ||= Identifiers.constants` (`lib/pubid/adobe.rb:38-39`).
Same pattern across its flavor modules.

## Threads / queues in the closure

Gems with Thread.new/Thread.start (scan): `activesupport concurrent-ruby down
drb ferrum fontisan fontist fractor git lutaml lutaml-store minitest omnizip
parallel process_executer relaton sparql-client timeout webrick`.

Verified contexts (from source):

- **activesupport**: comments/docs; `Queue` in testing/parallelization only →
  not compile-path.
- **concurrent-ruby**: thread pools via public API (`FixedThreadPool`, which
  metanorma's collection code creates) → useless inside a Ractor.
- **down**: wget stderr reader thread — network download helper.
- **drb**: RPC server threads — not compile.
- **ferrum**: browser automation (dispatcher queues) — relaton web fetch.
- **fontist**: CLI spinner thread; **fontisan**: thread pool
  (`utils/thread_pool.rb`) — font handling.
- **fractor**: worker pool / work queue (our runner; main side).
- **lutaml**: `store/events.rb` async thread — only for async store events.
- **minitest**: test only.
- **omnizip**: parallel worker pool (`Fractor::WorkQueue`) — zip compression.
- **parallel**: gem thread pool.
- **process_executer**: monitored pipe thread — external command runs.
- **relaton**: db queue + Thread per stdclass (fetch path) — biblio fetch.
- **sparql-client**: shutdown thread.
- **timeout**: watcher thread per Timeout.timeout (stdlib).
- **webrick**: HTTP server — not compile.
- **git**: command thread — not compile.

## Strategy

- No thread pools inside a worker Ractor (single GVL) — sequence, or dispatch
  as fractor/Ractor jobs.
- Fonts (fontist/fontisan) → boot phase / service.
- Network fetch (relaton/down/ferrum) → not in an offline compile; if used,
  main/service only.

Pass log: written pass 4 (audited pass 3, correcting leptris); next
read-and-audit.
