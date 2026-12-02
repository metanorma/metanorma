# Local render archive

The config records the Q1 baseline version and the four flavors eligible
for capture. G01 remains on hold. WMO moved to 1.20 and needs an approved
root `metanorma.yml` before it can be included.

Use Docker with the configured `metanorma/metanorma` tag already pulled for `linux/amd64`, the ci#504 runner platform.
Supply a fresh checkout of each sample repo at its intended source commit
(for the release, use fresh checkouts of upstream default branches). The script clones
each checkout's committed HEAD into a temporary directory, including
submodules, and renders its root `metanorma.yml`. Submodule URLs must be
reachable. It runs the image by repository digest and records the digest
and source SHAs in `MANIFEST.md`.

```sh
ruby script/baseline_archive /tmp/g01-baseline.tar.gz \
  iso=/path/to/mn-samples-iso iec=/path/to/mn-samples-iec \
  oiml=/path/to/mn-samples-oiml iala=/path/to/mn-samples-iala
```

The command requires a new output filename. It writes the archive only
after all selected flavors render. Use `--config PATH` for a separate trial
configuration. A sample without a root site manifest stops the capture.

Each `mn-samples-<flavor>/` directory contains the rendered site.
`manifests/mn-samples-<flavor>.ndjson` uses the
[ci#504 comparison format](https://github.com/metanorma/ci/blob/0275ae687e7d8766f793f45a58471c59a0b01a6d/.github/workflows/render-baseline.yml).
To inspect a local archive, use `tar -tzf /tmp/g01-baseline.tar.gz`. The script
has no upload step and does not update any CI baseline ref.
