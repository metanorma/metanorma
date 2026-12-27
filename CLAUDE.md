# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## ABSOLUTE RULE: the remaining legacy isodoc HTML mixins are FROZEN, and the legacy Word stack is gone

`html_engine: :document` is the HTML engine (default — `lib/metanorma/core/flavor_registry.rb`; the standoc/generic/iso processors pass it). New HTML work goes to the metanorma-document HTML renderer (`lib/metanorma/html/`) or the flavor's HTML renderer — never to isodoc.

The legacy isodoc HTML converter and the legacy Word (DOC/MHTML) stack have been removed. The mixins included by `IsoDoc::Common` remain ONLY as the reference for the parity comparison (B5, metanorma/ci#507). Do not add features, fix behaviour or change specs for these files. B6 (metanorma/metanorma#1545) removes them after parity sign-off.

Frozen (do not edit):
- `lib/isodoc/function/*`

Not frozen: `lib/isodoc/presentation_function/*` (the presentation XML stage, shared by both engines) and the document model/rng.

Word output is DOCX only, built with Uniword; `:doc` is another name for `:docx` and writes a `.docx` file. Standoc and generic flavors use `Metanorma::Docx::Converter` (`lib/metanorma/docx/`); a flavor with a Word layout of its own has its own adapter (`IsoDoc::Iso::Docx::Adapter` in metanorma-iso, `IsoDoc::Gb::Docx` in metanorma-gb). The old HTML-based Word converter (`IsoDoc::WordConvert`, `.doc` MHTML, html2doc) was deleted in metanorma/metanorma#1930: do not bring it back.

PDF/XSLT (`*.xsl`, PDF converters, PDF specs) is Intelligent2013's lane — do not edit.

New features (e.g. untitled clauses: metanorma/metanorma#1482) are implemented in the new engines only — HTML: metanorma-document; DOCX: the Uniword adapter; PDF: Intelligent2013.

See metanorma/metanorma#1752 for the scope and the comparisons:
- HTML: old `html_engine: :isodoc` (`IsoDoc::HtmlConvert`) vs new `html_engine: :document` (`Metanorma::Html`);
- Word: `doc` (MHTML) of the last gem release that had `IsoDoc::WordConvert` vs new `docx` (Uniword).
