# coding: utf-8

lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "metanorma/standoc/version"

Gem::Specification.new do |spec|
  spec.name          = "metanorma-standoc"
  spec.version       = Metanorma::Standoc::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "metanorma-standoc realises standards following the Metanorma standoc model"
  spec.description   = <<~DESCRIPTION
    metanorma-standoc realises standards following the Metanorma standoc model

    This gem is in active development.
  DESCRIPTION

  spec.homepage      = "https://github.com/metanorma/metanorma-standoc"
  spec.license       = "BSD-2-Clause"

  spec.bindir        = "bin"
  spec.require_paths = ["lib"]
  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features|bin|.github)/}) \
    || f.match(%r{Rakefile|bin/rspec})
  end
  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")

  spec.add_dependency "addressable", "~> 2.8"
  spec.add_dependency "asciidoctor", "~> 2.0.0"
  spec.add_dependency "base64"
  spec.add_dependency "crass", "~> 1.0.0"
  spec.add_dependency "csv"
  spec.add_dependency "html2doc"
  spec.add_dependency "htmlentities"
  spec.add_dependency "isodoc", "~> 3.7.46"
  spec.add_dependency "isoics"
  spec.add_dependency "leptris", "~> 1.9.440"
  spec.add_dependency "lutaml-model", "~> 0.8.214", "!= 0.8.215", "!= 0.8.216"
  spec.add_dependency "metanorma-core", "~> 0.2.3"
  spec.add_dependency "metanorma-document", "~> 0.5.3"
  spec.add_dependency "metanorma-mirror", "~> 1.0"
  spec.add_dependency "metanorma-plugin-glossarist", "~> 0.5"
  spec.add_dependency "metanorma-plugin-lutaml", "~> 0.7", ">= 0.7.74"
  spec.add_dependency "metanorma-plugin-plantuml", "~> 1.0.0"
  spec.add_dependency "metanorma-utils", "~> 2.0.15"
  spec.add_dependency "mime-types"
  spec.add_dependency "mml"
  spec.add_dependency "mn-requirements"
  spec.add_dependency "moxml", "~> 0.6.1"
  spec.add_dependency "nokogiri"
  spec.add_dependency "plurimath"
  spec.add_dependency "png_conform", "~> 0.1.7"
  spec.add_dependency "relaton", "~> 3.1.30"
  spec.add_dependency "relaton-iev", "~> 2.0"
  spec.add_dependency "svg_conform", "~> 0.2.7"
  spec.add_dependency "uri"
  spec.add_dependency "uuidtools"
  spec.add_dependency "vectory", "~> 0.13", ">= 0.13.2"

  spec.add_development_dependency "canon", "~> 0.3"
  spec.add_development_dependency "debug"
  spec.add_development_dependency "guard", "~> 2.14"
  spec.add_development_dependency "guard-rspec", "~> 4.7"
  spec.add_development_dependency "openssl"
  spec.add_development_dependency "rspec", "~> 3.6"
  spec.add_development_dependency "rubocop", "~> 1"
  spec.add_development_dependency "rubocop-performance"
  spec.add_development_dependency "sassc-embedded", "~> 1"
  spec.add_development_dependency "simplecov", "~> 0.15"
  spec.add_development_dependency "timecop", "~> 0.9"
  spec.add_development_dependency "vcr", "~> 6.1.0"
  spec.add_development_dependency "webmock"
  spec.metadata["rubygems_mfa_required"] = "true"
end
