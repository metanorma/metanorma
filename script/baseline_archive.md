# Local render archive

The config records the Q1 baseline version and its five flavors. Use
`metanorma/mn-samples-wmo` as the WMO checkout.

Use Docker with the configured `metanorma/metanorma` tag already pulled for `linux/amd64`, the ci#504 runner platform.
Supply a fresh checkout of each sample repo at its intended source commit
(for the release, use fresh checkouts of upstream default branches). The script clones
each checkout's committed HEAD into a temporary directory, including
submodules, and renders its root `metanorma.yml` for site-based flavors.
Submodule URLs must be reachable. The script runs the image by repository
digest and records the digest and source SHAs in `MANIFEST.md`.

```sh
ruby script/baseline_archive --taste-commit "$WMO_TASTE_SHA" /tmp/g01-baseline.tar.gz \
  iso=/path/to/mn-samples-iso iec=/path/to/mn-samples-iec \
  oiml=/path/to/mn-samples-oiml iala=/path/to/mn-samples-iala \
  wmo=/path/to/mn-samples-wmo
```

The command requires a new output filename. It writes the archive only
after all selected flavors render. Use `--config PATH` for a separate trial
configuration.

For WMO, set `WMO_TASTE_SHA` to the full commit SHA of the
`metanorma-taste` build in the pinned image. The archive builder enumerates
WMO documents under `sources/` using the same header rules as the full-flow
check. When a header has no output extensions, it uses the WMO taste
defaults: XML, HTML, PDF, and DOC. An empty WMO corpus stops capture.

`manifests/mn-samples-wmo.documents.yml` records each source, its requested
and captured formats, and both source commits. A PDF failure due to missing
licensed WMO fonts is recorded in the index. The other requested outputs
are preserved. Other rendering failures stop capture.

Each `mn-samples-<flavor>/` directory contains the rendered site.
`manifests/mn-samples-<flavor>.ndjson` uses the
[ci#504 comparison format](https://github.com/metanorma/ci/blob/0275ae687e7d8766f793f45a58471c59a0b01a6d/.github/workflows/render-baseline.yml).
To inspect a local archive, use `tar -tzf /tmp/g01-baseline.tar.gz`. The script
has no upload step and does not update any CI baseline ref.
