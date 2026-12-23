# Ractor component audit — pass 5: native extensions

Check of the actual bundled gem dirs (`Gem.loaded_specs` paths — the
arm64-darwin variants, not the pure-Ruby ones): compiled artifacts
(`*.bundle/*.so/*.dylib`) and Ractor awareness (`Ractor` mentions in lib).

## Native closure gems (bundled arm64-darwin dirs)

| gem | bins | ractor files | note |
|---|---|---|---|
| lutaml | 4 | 62 | Ractor-aware (per-Ractor caches 0.12.31-37; native lane NOT_HANDLED in workers) |
| semalume | 3 | 2 | native fixed (#41); catalog #70 open |
| rhoella | 4 | 0 in `lib/` | Ractor-aware code in `reference/ruby/` (publish_ractor_state) |
| kaleidl | 4 | 0 | **verify** (no Ractor awareness seen) |
| parsanol | 6 | 13 | Ractor-aware; Ruby 4.1 update |
| leptris | 8 | 7 | Ractor-safe; ser_buf ractor-local (1.10.9.1); segfault #2422 |
| yeptris | 4 | 14 | Ractor-aware |
| amath | 4 | 0 | **verify** |
| latexmath | 4 | 0 | **verify** |
| umath | 4 | 0 | **verify** |

Other compiled native (stdlib/small): bigdecimal, brotli, fiddle, io-console,
nkf, prism, strscan, websocket-driver, sqlite3, racc, ffi, libpng,
concurrent-ruby (no bins), thread_safe (none), json (builtin).

`rb_ext_ractor_safe` found in sources of: amath, bigdecimal, brotli,
latexmath, leptris, nkf, prism, racc, strscan, umath (sources); platform gems
ship binaries without .c (so absence of the string is not proof).

## Rule

- A native extension called from a non-main Ractor must declare
  `rb_ext_ractor_safe(true)`; otherwise either guard / fall back to a Ruby
  lane in workers (lutaml does this), or the call must stay in main.
- To verify: run each native call inside `Ractor.new` in a conformance spec.
- **verify list**: kaleidl, amath, latexmath, umath (no Ractor awareness).

Pass log: written pass 5 (after auditing pass 4); next read-and-audit.
