## [Unreleased]

### Added

- SiteModel fragment payloads: a view entry selected at clause/section grain resolves its page content as the fragment of that node inside its payload ancestor's model tree (authored anchor, `metadata.model_id`, number or title), rendered with the document root as context; no rendered-HTML slicing (sectionsplit replacement)
- NodeQuery `ancestor_kinds` selection (entries with a structural ancestor of the declared kinds)
- Collection pipeline compile reuse: already-supplied payload models are not recompiled from source, and compiled results are cached across emissions of the same documents
- Model image assets: model-absolute image sources are emitted under content-addressed site paths in both site serializers; fragment pages record their h1 clause heading in the in-document contents
- Update units and amendment records on divisions (`Components::UpdateUnits`), with `Document::UpdateUnits` to load anchor-keyed YAML registers and derive Records of Updates and change sets
- Full document model for all Metanorma XML flavors: ISO, IEC, IEEE, IETF, IHO, OIML, BIPM, ITU, OGC, CC, Ribose, and Standoc
- Autoload-based lazy loading across all modules — replaces eager `require_relative` chains
- Roundtrip test suite verifying XML parse → serialize fidelity for ISO, BIPM, CC, ITU, OGC, OIML, and collections
- GHA workflow (`roundtrip-samples.yml`) for automated roundtrip testing against live mn-samples sites
- `tasks/roundtrip_samples.rake` with flavor-to-model mapping and consolidated reporting
- Inline element models: LaTeX math, strike, underline, localized strings, formatted footnotes
- Missing XML attribute mappings: `ol@start`, `subdivision name@language`, `docidentifier@language`
- Mixed content and nested link support in inline elements

### Fixed

- Roundtrip fidelity: missing attributes, model corrections, and Canon config alignment
- Stale `Semantic::Root` reference in rake task
- Number substitution and label parity follow isodoc's explicit branch-number autonum: when the autonum marker carries the whole branch number ("A 1.1"), substitute and compare the rendered local label rather than the sequence segment

## [0.1.0] - 2022-03-11

- Initial release
