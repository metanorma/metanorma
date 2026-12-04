# coding: utf-8

require_relative "lib/isodoc/version"

Gem::Specification.new do |spec|
  spec.name          = "isodoc"
  spec.version       = IsoDoc::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "Convert documents in IsoDoc into Word and HTML " \
                       "in AsciiDoc."
  spec.description   = <<~DESCRIPTION
    isodoc converts documents in the IsoDoc document model into
    Microsoft Word and HTML.

    This gem is in active development.
  DESCRIPTION

  spec.homepage      = "https://github.com/metanorma/isodoc"
  spec.license       = "BSD-2-Clause"

  spec.bindir        = "bin"
  spec.require_paths = ["lib"]
  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features|bin|.github)/}) \
    || f.match(%r{Rakefile|bin/rspec})
  end
  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")

  spec.add_dependency "base64", ">= 0.1.0"
  spec.add_dependency "bigdecimal"
  # Bundled gems required directly by lib code: csv in presentation_function/{bibdata,inline}.rb, singleton in xref/xref_anchor.rb (metanorma/metanorma#669)
  spec.add_dependency "csv"
  spec.add_dependency "singleton"
  spec.add_dependency "html2doc", "~> 1.12"
  # The presentation math path calls Plurimath::NumberFormatter with the
  # symbols: kwarg, which plurimath 0.12 introduced (0.11 raises
  # ArgumentError). Direct call in this gem: the floor is a true gap.
  # 0.12.5 carries the Math-side option surface (plurimath#664/#665):
  # the stem writers take formatter/authority/format, which the
  # AsciiMath duplicate of each stem passes (metanorma/isodoc#976).
  # 0.12.6 declares the ISO 80000-1 English profile as the named
  # format en (plurimath#669), which the taste config documents
  # (metanorma/metanorma-taste#371): without it an opt-in raises
  # unknown number format.
  spec.add_dependency "plurimath", "~> 0.12.6"
  # spec.add_dependency "isodoc-i18n", "~> 1.5" # already in mn-requirements
  spec.add_dependency "relaton", "~> 3.1.1"
  # std_docid_semantic parses through the pubid monogem's flavor
  # registry (Pubid.eager_load_flavors!) — 2.x API, no per-flavor gems
  spec.add_dependency "pubid", "~> 2.0.3"
  # contenthash (Metanorma::Utils.contenthash) is called directly in
  # table-footnote and term-anchor paths; it exists from metanorma-utils
  # 2.0.0. Declared directly — do not rely on the isodoc-i18n transitive
  # floor (which could resolve a 1.x utils without the method).
  spec.add_dependency "metanorma-utils", "~> 2.0"
  spec.add_dependency "mn2pdf", ">= 2.13"
  spec.add_dependency "mn-requirements", "~> 0.5.0"
  # rhoella-cldr is the sealed CLDR data package rhoella reads; both are
  # declared because the spellout paths address the package directly
  # (CLDR library retirement, metanorma/isodoc#949). The floors are the
  # locale-tailored collation: index sorting passes the document
  # language to Rhoella::Collation.compare (metanorma/isodoc#975) and
  # reads the per-locale tailorings rhoella-cldr carries.
  spec.add_dependency "rhoella", "~> 0.3.0"
  spec.add_dependency "rhoella-cldr", "~> 0.2.4"
  spec.add_dependency "roman-numerals"
  spec.add_dependency "rouge", "~> 5.0"
  # lib/isodoc/css.rb requires sassc-embedded (SassC::Engine) at
  # SCSS-compile time; without a declared dependency, fresh minimal
  # bundles crash at populate_css (metanorma/isodoc#862)
  spec.add_dependency "sassc-embedded"
  spec.add_dependency "thread_safe"
  spec.add_dependency "uuidtools"

  # spec.metadata["rubygems_mfa_required"] = "true"
end
