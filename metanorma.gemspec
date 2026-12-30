lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "metanorma/version"

Gem::Specification.new do |spec|
  spec.name          = "metanorma"
  spec.version       = Metanorma::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "The consolidated Metanorma toolchain: document " \
                       "model, standoc processors and renderers"
  spec.description   = <<~DESCRIPTION
    The consolidated Metanorma gem: the document model (metanorma-document,
    metanorma-mirror, metanorma-mko), the Standoc and IsoDoc processors,
    the HTML renderer and the collection layer.
  DESCRIPTION

  spec.homepage      = "https://github.com/metanorma/metanorma"
  spec.license       = "BSD-2-Clause"

  spec.require_paths = ["lib"]
  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features|bin|.github)/}) \
    || f.match(%r{Rakefile|bin/rspec})
  end
  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")

  spec.add_dependency "addressable", "~> 2.8"
  spec.add_dependency "asciidoctor", "~> 2.0.0"
  spec.add_dependency "base64"
  spec.add_dependency "bigdecimal"
  # 3.0.14 supports the AsciiDoc bindings and uses the same lutaml gem as
  # Metanorma. Later releases dropped the ceradoc/metanorma builder.
  spec.add_dependency "ceradoc", ">= 3.0.14", "< 3.0.24"
  # The standalone frontend autoloads MetanormaInput from 2.0.57.
  spec.add_dependency "ceradoc-adoc", "~> 2.0", ">= 2.0.57"
  spec.add_dependency "concurrent-ruby"
  spec.add_dependency "crass", "~> 1.0.0"
  spec.add_dependency "csv"
  spec.add_dependency "fontist", "~> 3.0", ">= 3.0.48"
  spec.add_dependency "glossarist", "~> 2.14"
  spec.add_dependency "htmlentities", "~> 4.3.4"
  spec.add_dependency "image_size"
  spec.add_dependency "isoics"
  spec.add_dependency "japanese_calendar"
  spec.add_dependency "kaleidl", "~> 0.1.12"
  spec.add_dependency "leptris", "~> 1.10.1"
  spec.add_dependency "liquid", "~> 5.14"
  spec.add_dependency "logger"
  spec.add_dependency "lutaml", "~> 0.12.48"
  spec.add_dependency "marcel"
  spec.add_dependency "metanorma-taste", "~> 1.1.0"
  spec.add_dependency "mime-types"
  spec.add_dependency "mml", "~> 2.4"
  spec.add_dependency "mn2pdf", ">= 2.13"
  spec.add_dependency "moxml", "~> 0.6.55"
  # Not used here: the flavor gems still use Nokogiri without declaring it.
  spec.add_dependency "nokogiri", "~> 1.19"
  spec.add_dependency "plurimath", "~> 0.12.6"
  spec.add_dependency "png_conform", "~> 0.1.7"
  spec.add_dependency "precono", "~> 0.1"
  spec.add_dependency "pubid", "~> 2.0.3"
  spec.add_dependency "relaton", "~> 3.1.30", ">= 3.1.53"
  # 0.3.72 falls back to lambdas on Ruby 3, where Ractors cannot share Methods.
  spec.add_dependency "rhoella", "~> 0.3.72"
  spec.add_dependency "rhoella-cldr", "~> 0.2.5"
  spec.add_dependency "roman-numerals"
  spec.add_dependency "rubyzip", "~> 3.7"
  spec.add_dependency "semalume", "~> 0.1"
  spec.add_dependency "singleton"
  spec.add_dependency "sts", "~> 0.6.15"
  spec.add_dependency "svg_conform", "~> 0.2.7"
  spec.add_dependency "tsort"
  spec.add_dependency "uniword", "~> 1.7", ">= 1.7.21"
  spec.add_dependency "uri"
  spec.add_dependency "uuidtools"
  spec.add_dependency "vectory", "~> 0.13", ">= 0.13.2"

  spec.metadata["rubygems_mfa_required"] = "true"
end
