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
  spec.add_dependency "csv"
  spec.add_dependency "html2doc", "~> 1.12"
  spec.add_dependency "htmlentities"
  spec.add_dependency "image_size"
  spec.add_dependency "isodoc-i18n"
  spec.add_dependency "liquid"
  spec.add_dependency "metanorma-utils", "~> 2.0"
  spec.add_dependency "mn2pdf", ">= 2.13"
  spec.add_dependency "mn-requirements", "~> 0.5.0"
  spec.add_dependency "moxml"
  spec.add_dependency "nokogiri"
  spec.add_dependency "plurimath", "~> 0.12.13"
  spec.add_dependency "pubid", "~> 2.0.3"
  spec.add_dependency "relaton", "~> 3.1.30"
  spec.add_dependency "rhoella", "~> 0.3.4"
  spec.add_dependency "rhoella-cldr", "~> 0.2.5"
  spec.add_dependency "roman-numerals"
  spec.add_dependency "rouge", "~> 5.0"
  spec.add_dependency "sassc-embedded"
  spec.add_dependency "singleton"
  spec.add_dependency "uuidtools"
end
