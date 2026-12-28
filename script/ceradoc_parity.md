# Model front-end parity gate

`script/ceradoc_parity.rb` is the corpus verification gate proving that the
model front end produces XML identical to the legacy Asciidoctor front end:

    AsciiDoc -> ceradoc CoreModel -> Metanorma::Document model -> XML

The candidate leg compiles the source with `frontend: :model`
(`Metanorma::Compile#model_frontend?`, `lib/metanorma/compile/compile.rb`);
the baseline leg compiles the same source through the legacy Asciidoctor
front end (no `frontend` option).

## Protocol

1. **Baseline leg** - legacy Asciidoctor front end. For the release gate this
   is the **old released toolchain**: either a released `metanorma` gem
   pinned in a separate bundle (`gem:<version>`) or the official
   `metanorma/metanorma` CI image (`docker`). `--baseline=current` uses the
   current checkout's gem for both legs (legacy = no `frontend` option,
   candidate = `frontend: :model`); it is the fast local development gate and
   cannot catch a regression shared by both front ends of the new gem.
2. **Candidate leg** - same source, same compile options, with
   `frontend: :model`: AsciiDoc is parsed into the ceradoc CoreModel, built
   into the flavor's `Metanorma::Document` model, and serialized to XML.
3. **Compared artifacts** - both legs compile into separate temporary output
   directories with `novalid: true` and `install_fonts: false`:
   - semantic XML: `extension_keys: [:xml]`, output `<stem>.xml`;
   - presentation XML: `extension_keys: [:presentation]`, output
     `<stem>.presentation.xml`.
   `--compare=both` (default) compares both; `--compare=semantic` or
   `--compare=presentation` (or a comma-separated list) selects one.
4. **Result** - each document/format is `IDENTICAL` or `DIFFERS` (first
   differing line number and content, legacy/candidate line counts, number of
   differing lines) or `ERROR` (a leg failed to compile). A summary table is
   printed at the end; the exit status is non-zero on any difference or
   error.

## Running

```sh
# single document (both semantic and presentation XML)
bundle exec ruby script/ceradoc_parity.rb path/to/document.adoc

# only presentation XML, with an explicit flavor override
bundle exec ruby script/ceradoc_parity.rb --compare=presentation \
  --flavor=iso path/to/document.adoc

# a sample repository: every .adoc under sources/ whose header declares
# :mn-document-class: / :flavor:
bundle exec ruby script/ceradoc_parity.rb ~/src/mn/mn-samples-iso

# a glob, e.g. one document per document kind
bundle exec ruby script/ceradoc_parity.rb \
  '~/src/mn/mn-samples-iso/sources/*/document.adoc'
```

A positional `PATH` may be an `.adoc` file, a directory, or a glob.
Directories are scanned recursively under `sources/` when present (else the
directory itself) and keep the files that declare a Metanorma class/flavor
in their header; a directory with no such headers falls back to every `.adoc`
file, in which case pass `--flavor`. The flavor defaults to the source
header (`:mn-document-class:`, `:document-class:`, `:flavor:`,
`:mn-flavor:`), then an `mn-samples-<flavor>` path hint; `--flavor` overrides
both.

## Corpora

Run in this order:

1. **`~/src/mn/mn-samples-iso` first.** Eight document kinds under
   `sources/`: `amendment`, `directives`, `guide`, `international-standard`,
   `international-workshop-agreement`,
   `publicly-available-specification`, `technical-report`,
   `technical-specification`. Five expose the top-level
   `sources/<kind>/document.adoc`; the other three nest their documents
   (for example `sources/directives/part1/document.adoc`,
   `sources/international-standard/rice-2023/document-en.adoc`,
   `sources/amendment/rice-2023/document-en.final.adoc`). Start with the
   main document of each kind before the full matrix of draft stages,
   languages and parts.
2. **The other `~/src/mn/mn-samples-*` checkouts**, in the priority listed
   in `script/full_flow_flavors.yml` (`iec`, `oiml`, `iala`, `wmo`, `cie`),
   then the remaining sample repositories (`iho`, etc.). Each sample repo's
   header `:mn-document-class:` (including tastes such as `oiml-cs`) is the
   compile type.

## Baseline modes

- `--baseline=current` (implemented): both legs use this checkout's gem.
  Legacy = no `frontend` option; candidate = `frontend: :model`.
- `--baseline=gem:<version>` (documented; not yet implemented in the
  runner): the baseline leg compiles the legacy front end under a separate
  Gemfile pinned to the released `metanorma` gem `<version>` (and its
  matching flavor gems), run in a subprocess via `BUNDLE_GEMFILE`, and its
  `.xml` / `.presentation.xml` are collected for comparison; the candidate
  leg stays local with `frontend: :model`. Remaining work: provision and
  validate the pinned bundle for the version, invoke it per document, and
  copy its outputs into the comparison directory.
- `--baseline=docker` (documented; not yet implemented in the runner): the
  baseline leg runs the official `metanorma/metanorma` CI image (using the
  tag/digest discipline of `script/baseline_archive`) to render the legacy
  outputs; the candidate leg stays local with `frontend: :model`. Remaining
  work: pull/pin the image digest, mount the source and an output directory,
  invoke the image's compiler for the selected extensions, and read back
  the produced XML.

## Normalization policy

The gate is strict by default: the full files are compared byte for byte
and any difference fails the run. No normalization is applied silently.

- **Whitespace**: whitespace-only text nodes and formatting whitespace are
  not normalized by default; a whitespace difference is reported as a
  difference. `--normalize=canonical` compares a structural canonical form
  instead: the XML is parsed and re-emitted with attributes sorted, comments
  dropped, whitespace-only text nodes dropped and other text whitespace
  collapsed to a single space. Use it to compare structure/content where the
  two front ends pretty-print differently; the run header names it.
- **Attribute order**: XML attribute order is semantically insignificant,
  but the default gate treats a reordering as a difference; `canonical`
  sorts attributes.
- **Generated ids**: differences in generated ids (for example `_uuid`
  placeholders or parser-generated anchors) are real differences and are
  never masked by default. The one declared exception is
  `--normalize=ids`: both legs' `_<uuid>` generated ids are replaced by the
  single placeholder `_GEN` before comparison (generated ids are
  interchangeable; the random UUIDs both front ends mint can never match
  byte for byte). The run header names the active normalization, and an
  `IDENTICAL (normalised)` result records that raw bytes differed. Run
  without the option for strict byte comparison.

The model front end suppresses ceradoc's generated section ids unless the
source authored an anchor (`lib/metanorma/document/builder.rb`,
`generated_section_ids`); parity expects that to match the legacy output
without normalization.

## Options

- `--compare=both|semantic|presentation` (or a comma-separated list):
  formats to compare (default `both`).
- `--flavor=FLAVOR`: override the detected flavor.
- `--baseline=MODE`: `current`, `gem:<version>`, or `docker`.
- `--normalize=LIST`: declared normalizations before comparison; accepted
  values are `ids` and `canonical` (see Normalization policy). Default: none.

