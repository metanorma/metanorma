lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "metanorma/core/version"

Gem::Specification.new do |spec|
  spec.name          = "metanorma-core"
  spec.version       = Metanorma::Core::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "Metanorma Core"
  spec.description   = <<~DESCRIPTION
    Core library for Metanorma processor registration and plugin dependencies
  DESCRIPTION

  spec.homepage      = "https://github.com/metanorma/metanorma-core"
  spec.license       = "BSD-2-Clause"
  spec.bindir        = "bin"
  spec.require_paths = ["lib"]
  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features|bin|.github)/}) \
    || f.match(%r{Rakefile|bin/rspec})
  end
  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")

  spec.add_dependency "asciidoctor"
  spec.add_dependency "metanorma-taste", "~> 1.1.0"
  spec.add_dependency "metanorma-utils"
  spec.add_dependency "nokogiri", "~> 1.19"
  spec.add_dependency "singleton"
end
