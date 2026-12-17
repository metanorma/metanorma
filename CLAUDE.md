# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## ABSOLUTE RULE: the legacy isodoc HTML and Word (DOC/MHTML) stacks are FROZEN

`html_engine: :document` is the HTML engine (default — `lib/metanorma/core/flavor_registry.rb`; the standoc/generic/iso processors pass it). New HTML work goes to the metanorma-document HTML renderer (`lib/metanorma/html/`) or the flavor's HTML renderer — never to isodoc.

The legacy isodoc HTML generation (`lib/isodoc/html_convert.rb`, `lib/isodoc/html_function.rb`, `lib/isodoc/html_function/*`, the `lib/isodoc/function/*` mixins included by `IsoDoc::Common`) and the legacy Word generation (`lib/isodoc/word_convert.rb`, `lib/isodoc/word_function.rb`, `lib/isodoc/word_function/*`) are kept ONLY as the reference side of the old-vs-new parity comparison (B5, metanorma/ci#507). They are FROZEN: no feature, no behaviour fix, no spec change. They are deleted under B6 (metanorma/metanorma#1545) after the parity sign-off.

Frozen (do not edit):
- `lib/isodoc/html_convert.rb`
- `lib/isodoc/html_function.rb`, `lib/isodoc/html_function/*`
- `lib/isodoc/function/*`
- `lib/isodoc/word_convert.rb`, `lib/isodoc/word_function.rb`, `lib/isodoc/word_function/*`

Not frozen: `lib/isodoc/presentation_function/*` (the presentation XML stage, shared by both engines) and the document model/rng.

`IsoDoc::WordConvert` is NOT DOCX. It produces the legacy `.doc` MHTML. Word output is DOCX via Uniword (`IsoDoc::Iso::Docx::Adapter` in metanorma-iso; `IsoDoc::Gb::Docx` in metanorma-gb).

PDF/XSLT (`*.xsl`, PDF converters, PDF specs) is Intelligent2013's lane — do not edit.

New features (e.g. untitled clauses: metanorma/metanorma#1482) are implemented in the new engines only — HTML: metanorma-document; DOCX: the Uniword adapter; PDF: Intelligent2013.

See metanorma/metanorma#1752 for the scope and the comparisons:
- HTML: old `html_engine: :isodoc` (`IsoDoc::HtmlConvert`) vs new `html_engine: :document` (`Metanorma::Html`);
- Word: old `doc` (`IsoDoc::WordConvert`, MHTML) vs new `docx` (Uniword).
