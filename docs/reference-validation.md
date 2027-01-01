# External reference validation: lazy reference nodes and format validators

Status: prototype in `metanorma` core (this repository); Ceradoc upstream
lifecycle issue drafted, not yet filed.

## Direction

SVGs and other external assets (images, YAML/JSON/LML data files) are
**reference nodes** in the document/Ceradoc graph. Referencing is better
than eager loading: a reference starts as a target, its lifecycle moves
through

```
unchecked -> checked (referenced file exists) -> validated (format-specific validator ran)
                 \-> missing                      \-> invalid (diagnostics explain why)
```

Different formats use different validators: images through the
Claricle/Eikogram SVG conformance and repair pipeline; YAML/JSON/LML
through Lutaml parsing plus schema/model checks; future formats register
their own validator. Validation must not force every asset into memory:
nodes hold metadata and diagnostics, content is read only when a
validator or an embed step asks for it.

## Current state (why this is needed)

Ceradoc already models references as edges:

- `Ceradoc::CoreModel::Image` is an `EdgeCarrier`; `derive_edge` builds an
  `image_ref` edge whose `Address` is a path (or URL) and whose options
  carry alt text.
- `Ceradoc::Reference::Validation` walks `edges` and resolves each against
  a catalog, producing `Resolved` / `Missing` / `Ambiguous` / `Deferred`
  results and `Validation::Diagnostic`s with an `Origin`.

What Ceradoc does not own today is the file-level lifecycle and
format-specific validation:

- resolution asks catalogs for a Content node; it does not check that a
  referenced file exists on disk, nor validate its bytes;
- there is no `checked -> validated` state, validator registry, or
  per-reference validation cache;
- there is no realization seam that lets a consumer read asset content
  lazily for embedding or repair.

In Metanorma's model front end the same gap showed up as a crash
(metanorma/metanorma#2173): `SvgImages.inline_content` read SVG source
files raw and embedded them, and an XML 1.0 illegal control character
(U+0001 in `figure-1.svg`'s `aria-label`) reached `Moxml.parse` as an
unhandled parse error. The legacy cleanup path (`read_in_if_svg?`) and
validation stage (`svg_validate`) also read/validated only the inline
`//m:svg`, never the source file through Claricle's well-formedness gate
(Eikogram's direct validator reports the same file as valid; see
eikogram/eikogram-svg-ruby#259).

## Prototype (Metanorma::Document::Reference)

Implemented in `lib/metanorma/document/reference.rb` and
`lib/metanorma/document/reference/**`:

- **`Reference::Node`** (`node.rb`) — a `Lutaml::Model::Serializable` node
  holding `target`, `kind`, `base_dir`, `resolved_path`, `media_type`,
  `status` (`unchecked`, `checked`, `missing`, `validated`, `invalid`),
  `validator`, and typed `Metanorma::Diagnostic` collection. Lifecycle:
  - `check!` resolves a local target and sets `checked`/`missing`; URLs
    and data URIs are external and are marked `checked` without network or
    disk access.
  - `validate!` looks up the registered validator by media type or file
    extension, runs it, applies status/diagnostics, and caches metadata.
  - `Node.from_edge(edge, base_dir:)` builds a node from a
    `Ceradoc::Reference::Edge` (e.g. the `image_ref` edge derived from a
    `Ceradoc::CoreModel::Image`).
- **`Reference::ValidatorRegistry`** (`validator_registry.rb`) — keyed by
  normalized media type (parameters stripped) and file extension.
  Validators are stateless objects exposing `media_types`, `extensions`,
  and `validate(path, **options) -> ValidationResult`.
- **`Reference::ValidationResult`** (`validation_result.rb`) — `valid`,
  `diagnostics`, and an optional `content` (effective repaired/remediated
  bytes for an embed step). `#without_content` strips the payload; only
  that metadata form is cached.
- **`Reference::Cache`** (`cache.rb`) — per-Ractor/per-Thread cache keyed
  by resolved path, file size/mtime, validator, options and profile.
  Content is never stored; when `include_content: true` the cache is not
  read for content.
- **`Validators::Svg`** (`validators/svg.rb`) — Claricle conformance gate
  and deterministic repair (`svg.not_well_formed`,
  `svg.illegal_character_removed`, `viewbox_generation`, ...) plus, when
  a profile is supplied, Eikogram conformance validation and remediation.
  Diagnostics carry the asset path and line/column
  (`Metanorma::Diagnostic::SourceSpan`); profiles are loaded as Eikogram
  profile objects through `Metanorma::Image`.
- **`Validators::Structured`** (`validators/structured.rb`) — prototype
  YAML/JSON/LML validator: JSON/YAML syntax via Lutaml models (or
  Ruby's parsers without a model), Lutaml model `#validate` for schema
  errors (`REF_SCHEMA`), with file/line/column diagnostics.

`Metanorma::Image` gained the SVG conformance/repair boundary
(`lib/metanorma/image/svg_conformance.rb`): `svg_conformance_report`,
`svg_repair`, `svg_conform_profile(_file)`, `svg_conform_validate`,
`svg_conform_validator`, `svg_conform_document`,
`svg_conform_remediation_engine`, `svg_illegal_character_position`, and
`svg_parse_position`. Claricle/Eikogram stay inside the image adapter; the
document layer only calls `Metanorma::Image`. `eikogram/svg/conform` is in
`ClaricleBackend::DELEGATE_REQUIRES` so the main Ractor loads it before
worker Ractors start.

Integration points:

- `Document::Builder::SvgImages.inline_content` validates/repairs the
  source SVG through `Reference::Node#validate!(repair: true,
  include_content: true)` before embedding; an unrepairable file embeds
  nothing rather than crashing `Moxml.parse`.
- `Validate::Image#svg_validate` validates source SVG files through
  `Validators::Svg` with the document's conformance profile (remediation
  applied to the embedded inline SVG) and emits structured diagnostics
  carrying the source path/position; inline `//m:svg` from a validated
  source is skipped to avoid duplicate work/diagnostics. Inline validation
  now runs through Eikogram::Svg::Conform via `Metanorma::Image` instead
  of the legacy `svg_conform` direct path (existing profile-resolution
  behavior preserved).
- `Cleanup::Image#read_in_if_svg?` (legacy cleanup path) uses the same
  Claricle repair step before embedding.
- `STANDOC_77` (repaired SVG, warning), `STANDOC_78` (invalid SVG, error)
  and `STANDOC_79` (SVG warning, info) were added to the Standoc message
  table.

## Tradeoffs

### Ceradoc-generic lifecycle vs Metanorma format validators

- Ceradoc is the format-agnostic graph/model layer. The node lifecycle
  (`unchecked -> checked -> validated`), edge-kind/address binding,
  status/diagnostics shape and cache keying are generic and belong at the
  Ceradoc boundary so every consumer (Metanorma, collections, agents)
  shares one contract.
- Format validators are domain knowledge: Claricle/Eikogram for SVG,
  Lutaml/schema for YAML/JSON/LML, Ceradoc parse for documents. They
  should be registered by the consuming library/plugin, never hard-coded
  in Ceradoc. The prototype keeps the registry in
  `Metanorma::Document::Reference` because Ceradoc's current
  `Reference::Validation` only resolves edges and has no validator seam;
  the drafted Ceradoc issue proposes moving the generic lifecycle upstream
  while keeping validators external.
- Diagnostics vocabulary differs per layer: Ceradoc's reference
  diagnostics use `<status>_<kind>` codes and `Origin`; Metanorma's
  `Diagnostic` carries `rule_id`/`message_ref`, `SourceSpan(file, line,
  column)`, `policy`, and `remediation`. A shared future model should let
  Ceradoc carry an opaque consumer diagnostic or map the generic fields
  (state, path, origin) into the consumer's diagnostic type.

### Laziness vs memory

- `Node` stores only metadata (target, resolved path, media type, status,
  diagnostics). Content is loaded when a validator needs it and returned
  in `ValidationResult#content` only with `include_content: true`.
- Cache entries are metadata-only (`#without_content`), so caching never
  retains asset bytes. The cost is that a repeated reference that needs
  content (several images pointing at the same SVG) re-reads/re-validates
  when `include_content: true`; a bounded, opt-in content cache keyed by
  digest can be added for hot files.
- Validation still reads the file into memory once per validator call
  (Claricle's REXML gate and Eikogram conformance need bytes/streams).
  A future streaming validator protocol can keep large non-SVG assets out
  of memory entirely.

### Caching and invalidation

- The prototype cache key is
  `[resolved_path, size, mtime, validator, repair, profile, options]` and
  is per Ractor/Thread (never shared across Ractors). mtime+size can miss
  same-size same-mtime edits; a content digest in the key (or in
  `Node#checksum`) is the production invalidation rule.
- `include_content: true` bypasses cache reads (a repaired content payload
  is not cached), but still writes metadata for later metadata-only calls.

### Validation policy vs node validity

- A node's `valid|invalid` status reflects whether validation found
  errors; independent of that, individual diagnostics carry a policy
  (`error`/`warning`/`info`) used by the compile gate. This preserves
  existing behavior where profile conformance findings are `STANDOC_55`
  warnings (severity 2) while a failed remediation is `STANDOC_56`
  (severity 1, error) and an unrepairable well-formedness failure is
  `STANDOC_78` (error).
- Claricle's public conformance/repair API accepts only gem-shipped
  profile names (`base`, ...), while Metanorma owns custom profiles
  (`metanorma.yml`, flavor profiles). The SVG validator therefore uses
  Claricle for the well-formedness gate and deterministic repair (base
  profile) and `Eikogram::Svg::Conform::Profile.load_from_file` through
  `Metanorma::Image` for the document's conformance profile and
  remediations. When Claricle exposes custom profiles, the Eikogram branch
  can collapse back into Claricle.

### External targets

- URLs and data URIs are marked `checked` without network access and are
  not validated in this prototype. Remote fetching needs an explicit
  policy (allow-list, offline default, cache TTL) and belongs behind a
  validator/realizer, not in `Node#check!`.

### Plugin extensibility

- Registration is OCP: plugins call
  `registry.register(validator)` for new media types/extensions. One
  validator per media type/extension today; a future chain can run
  multiple validators (syntax then schema then policy) and combine
  diagnostics. SVG profiles are already data-driven (YAML) and loaded
  through the existing `Standoc::ConformProfiles` registry.

### Ractor safety

- Registry and cache live in per-Ractor storage
  (`Ractor.current[]` on Ruby 3.4+, `Thread.current` fallback); the
  default registry is built lazily inside the calling Ractor from
  stateless validator instances.
- Claricle and Eikogram keep their state per Ractor
  (`Claricle::Context`, `Eikogram::Svg.context`, profile cache);
  `ClaricleBackend::DELEGATE_REQUIRES` now loads `eikogram/svg/conform`
  in the main Ractor at seal time, and `RactorSeal.seal_model_frontend!`
  loads/seals `Metanorma::Document::Reference`.
- Content strings are passed to callers and never stored on shared
  objects.

## Upstream Ceradoc issue (drafted, not filed)

Draft text: `/tmp/ceradoc-reference-lifecycle-issue.md`. It proposes:
generic reference-node lifecycle states, a format validator registry
(media type/extension), lazy realization, metadata-only caching, edge →
node binding for `image_ref`/`include`/other external kinds, and a
diagnostic hand-off that preserves consumer diagnostics.

## Follow-ups

1. Discuss/file the Ceradoc lifecycle issue with the owner; once Ceradoc
   owns the generic node/status/registry seam, `Metanorma::Document::Reference`
   can become a thin adapter registering Metanorma validators.
2. Add content digest invalidation and optional bounded content caching.
3. Extend structured validators with a JSON Schema / Lutaml schema registry
   keyed by media type, and add validators for plugin data formats.
4. Remove the remaining direct `svg_conform` test/gemspec dependency when
   the owner decides on the dependency requirement (gemspec changes are
   requirements decisions, not made here).
5. Remote reference policy (fetch allow-list, offline default, TTL) when a
   fetcher is introduced.
