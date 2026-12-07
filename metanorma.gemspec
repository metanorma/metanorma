lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "metanorma/version"

Gem::Specification.new do |spec|
  spec.name          = "metanorma"
  spec.version       = Metanorma::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "Metanorma is the standard of standards; the metanorma gem allows you to create any standard document type supported by Metanorma."
  spec.description   = "Library to process any Metanorma standard."
  spec.homepage      = "https://github.com/metanorma/metanorma"
  spec.license       = "BSD-2-Clause"

  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features|bin|.github)/}) \
    || f.match(%r{Rakefile|bin/rspec}) \
    || f.match(%r{flake|\.(?:direnv|pryrc|irbrc|nix)})
  end
  spec.extra_rdoc_files = %w[README.adoc CHANGELOG.adoc LICENSE.txt]
  spec.bindir        = "bin"
  # spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")

  spec.add_runtime_dependency "asciidoctor"
  spec.add_runtime_dependency "concurrent-ruby"
  spec.add_runtime_dependency "fontist", "~> 3.0", ">= 3.0.29"
  spec.add_runtime_dependency "htmlentities"
  spec.add_runtime_dependency "isodoc", "~> 3.7.36"
  spec.add_runtime_dependency "marcel"
  spec.add_runtime_dependency "metanorma-core"
  # metanorma-plugin-lutaml is required by Metanorma::Compile: the XMI
  # macro caches are flushed at the conversion/output phase boundary
  # (CacheRegistry shipped in 0.7.46)
  spec.add_runtime_dependency "metanorma-plugin-lutaml", "~> 0.7.46"
  spec.add_runtime_dependency "metanorma-standoc", "~> 3.5"
  spec.add_runtime_dependency "mn2pdf", "~> 2"
  # XML handling goes through the Moxml facade (lib/metanorma/collection/renderer/utils.rb);
  # leptris is the primary adapter. The remaining direct Nokogiri call sites in the
  # collection renderer (metanorma#747) still load nokogiri transitively until that
  # migration moves them onto the facade.
  spec.add_runtime_dependency "moxml", "~> 0.6"
  spec.add_runtime_dependency "leptris", "~> 1.9"
  spec.add_development_dependency "canon" #, "= 0.2.3"
  spec.add_development_dependency "metanorma-iho"
  spec.add_development_dependency "metanorma-iso"

  # Metanorma::Collection uses Relaton::Cli.parse_xml, shipped in relaton >= 3.1
  spec.add_dependency "relaton", "~> 3.1.24"

  # Bundled-gem successor required directly by lib code: compile_options.rb
  # uses csv. Ruby 4 warns on undeclared bundled gems and pruned bundles
  # would fail (epic metanorma/metanorma#669).
  spec.add_dependency "csv"
end
