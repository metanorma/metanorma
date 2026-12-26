# TODO — Document model builder (model-only architecture), metanorma core

Rules in force:
- Models only: no `to_*`/`from_*` of XML/HASH/YAML/JSON anywhere in the
  process; the single `document.to_xml` at the end is the only serialization.
- No Nokogiri, no XPath, no hand-edited source text in the builder path.
- SSOT: one kind of model per kind of data. Bibliographic data (the document's
  bibdata and cited items) is Relaton's own model (`Relaton::<Flavor>::ItemData`,
  identifiers as Pubid through `Relaton::Iso::Docidentifier`); the document
  roots hold it (`attribute :bibdata, Relaton::Iso::Bibdata`;
  `ReferencesSection#references` typed `Relaton::Bib::Bibitem`).
- No library names inside the Metanorma namespace: the builder is
  `Metanorma::Document::Builder` (core) / `Metanorma::<Flavor>::Document::Builder`
  (flavor gem), the input processor `Metanorma::Input::Document`.
- Library sources are read from `~/src/relaton/relaton`, `~/src/pubid/pubid`,
  `~/src/lutaml/lutaml`, `~/src/ceradoc/ceradoc` — never installed gems.

## Done (2026-12-26)
- [x] Format-agnostic source front end: `Builder::Source` dispatches to
      per-format adapters (`Source::Format` base = generic Ceradoc parse +
      include resolution for every Ceradoc input: latex, cham, html, docx,
      odt, oscal; `Source::AsciiDoc`, `Source::Markdown` declare their
      format names and register on load). The AsciiDoc source rules
      (authored section ids, bare cross references, typographic
      replacements, the stem notation the block style or the document's
      `stem` attribute selects) live in `Source::AsciiDoc`; the old
      `AsciiDocInput`/`AsciiDocReplacements` builder modules are gone.
- [x] Stems through Plurimath: the stem's declared notation (AsciiMath,
      LaTeX) selects the stem type the model records, and an expression
      the notation cannot parse is rejected as unsupported.
- [x] Specs: `spec/metanorma/document/builder/source_spec.rb` (adapter
      registry, stem block notation, Markdown adapter), builder stem specs.
- [x] `ExampleBlock` includes the inline Vocabulary (mixed content mapped
      in order), so a table-cell example that is inline-only parses with
      its runs and inline elements; the hand-written `fmt-source` mapping
      the vocabulary already provides is gone.
- [x] No XML/HTML strings in model work: the GB committee body name is a
      constructed `LocalizedName`; `PlainText` reads a built model's mixed
      content from the attribute its content mapping names (not only
      `element_order`/`text`); the HTML renderer's number-only-title check
      splits the fmt-title model's caption-label spans
      (`caption_label_split`) instead of parsing the rendered HTML.
- [x] Relaton-shaped bibdata readers (the earlier reads were the pre-Relaton
      model shapes and broke taste and committee resolution):
      `Flavor#publisher_matches?` reads the organization abbreviation's
      content (`Relaton::Bib::LocalizedString`, was `abbrev.to_s`) — the
      kaleidl taste numbering resolved to the base flavor before; the
      committee transformer reads the Relaton date (`at`, else
      `from`/`to`/`text`, was `on.content`) and subdivision identifier
      content through `PlainText` (was `.value`) — unit references got no
      date and the IETF/ISO notation matching raised.
- [x] ceradoc 3.0.32 dropped its Metanorma-specific transforms by design:
      ceradoc is ONE format-agnostic gem and knows nothing of Metanorma
      (`ceradoc-markdown` / `ceradoc-adoc` / `ceradoc-docx` / `ceradoc-html` /
      `ceradoc-mirror` are old legacy gems, not a layout to depend on).
      `Builder::Source::Markdown::Transform` now carries the Markdown ->
      CoreModel semantic shaping in metanorma, on top of ceradoc's generic
      `Ceradoc::Markdown::Transform::ToCoreModel`: it maps ceradoc's
      Markdown model (Text, Link/CrossReference -> CrossReferenceElement
      or LinkElement, Image, Strong/Emphasis/Code, Math -> stem,
      AttributeList, Table, Blockquote, Admonition, ExampleBlock, the
      document title and frontmatter) to the CoreModel; no inline grammar
      is re-parsed. Verified against the old `MetanormaInput` output on a
      document exercising every shape (identical apart from newline text
      splitting) and the builder source specs under ceradoc 3.0.32.
- [x] Nokogiri nowhere in core: `noko_parity_harness_spec.rb` is
      re-baselined on golden canonical trees from the Moxml fragment seam
      (its nokogiri reference side, and its literal `\#{…}` interpolation
      that had made the comparison vacuous, are gone);
      `spec/metanorma/no_nokogiri_in_lib_spec.rb` now guards lib/ AND
      spec/, and the `nokogiri` dependency is out of metanorma.gemspec.

## Done (2026-12-25)
- [x] Namespace: `lib/metanorma/ceradoc*` → `lib/metanorma/document/builder.rb`
      + `lib/metanorma/document/builder/{blocks,source,ascii_doc_input,
      ascii_doc_replacements,attributes,bibliography,flavor_converter}.rb`;
      `Metanorma::Input::Ceradoc` → `Metanorma::Input::Document`; compile
      wiring (`model_frontend?`, `process_input_document`).
- [x] Bibliographic data is Relaton's model: standoc `bibliography_data` and
      bibliography entries build `Relaton::Bib::ItemData`; roots
      (`Metanorma::Document::Root`, `Standoc::Document::Root`) typed
      `::Relaton::Bib::Bibdata`; `ReferencesSection#references` typed
      `::Relaton::Bib::Bibitem`; `Builder::Bibliography` returns the fetched
      Relaton record or the item built from the parsed citation (Pubid
      identifier routed through `Relaton::Registry`, publishers from the
      Pubid identifier, organization names from `Relaton.organization`).
- [x] `NativeModels.relaton_bibdata` returns the Relaton item the model
      carries (no XML round trip); `ModelAccess.val` reads Relaton data
      items (plain readers) as well as lutaml models.
- [x] Deleted the Nokogiri bibdata builder and the core ISO builder (the ISO
      builder lives in metanorma-iso as `Metanorma::Iso::Document::Builder`).
- [x] Specs assert on models (no Nokogiri): `spec/metanorma/document/
      builder_spec.rb`, `spec/metanorma/input/document_spec.rb`.

## Remaining
- [ ] Compile option value `frontend: :ceradoc` / `input_format: "ceradoc"`
      carries a library name; rename to a model-neutral value (CLI surface —
      coordinate with metanorma-cli).
- [ ] `Builder::FlavorConverter` still locates the legacy flavor converter
      (`Metanorma::<Flavor>::Converter`) for the reference parser
      (`reference1code`, `biblio_cutoff`, `unfetchable_ref_code?`,
      `supply_ref_prefix`) and `version`/`schema_version`; replace with
      Relaton/own code when the legacy converter is deleted.
      `Builder::Bibliography#reference_source` builds that parser's input
      string (`<ref id=…>[…]</ref>, <em>…</em>`) — gone with it.
- [ ] STS output is still string-post-processed after `model.to_xml`:
      `Metanorma::Document::Sts.convert` injects namespaces and
      processing-meta and rewrites `lang` → `xml:lang` with regexes;
      `coerce_html_input` re-parses a model for the renderer. The STS
      transformers (core and ISO) capture provision/table/math content as
      XML strings (`TableBlock.from_xml(table_xml)`, `<fmt-provision>`
      regex, `mathml_builder` wrapping `<math xmlns=…>`, `math.to_xml` in
      the paragraph/table transformers). Type that content on the models
      (`Mml::V3::Math`, `TableBlock`, provision models) and move the
      namespace declarations / `xml:lang` / processing-meta onto the
      sts-ruby models (metanorma/sts-ruby), so `convert` is `to_xml`.
- [ ] Model builders own the complete document: boilerplate text, prescribed
      titles, anchors/ids from the model, citations/citeas, xref → eref,
      bibliography sorting, MathML, data-URI images (no cleanup passes).
- [ ] Legacy presentation-XML round-trip specs (fixtures with the legacy
      `iso-standard` root/namespace) fail on the lutaml `model`-bound
      attribute path for out-of-namespace documents (lutaml
      `model_transform.rb` calls `mappings_for` on the Relaton item);
      these fixtures are the legacy pipeline scheduled for deletion.
- [ ] Parity harness re-baselined on model content/structure.
- [ ] Commit with explicit paths (no `git add -A`), push to the PR branch
      `feat/ceradoc-document-frontend` (PR #2008); update the PR body via
      `--body-file`.
