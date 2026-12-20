# frozen_string_literal: true

require_relative "lib/metanorma/document/version"

Gem::Specification.new do |spec|
  spec.name          = "metanorma-document"
  spec.version       = Metanorma::Document::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "Library for Metanorma document XML"
  spec.description   = "A Ruby library for representing and processing Metanorma document XML, providing a comprehensive model for standards documents with support for various metadata, content blocks, and structured markup."
  spec.homepage      = "https://github.com/metanorma/metanorma-document"
  spec.license       = "BSD-2-Clause"
  spec.required_ruby_version = ">= 3.3"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/metanorma/metanorma-document"
  spec.metadata["changelog_uri"] = "https://github.com/metanorma/metanorma-document/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__,
                                             err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ Gemfile .gitignore .rspec spec/ .github/
                          .rubocop.yml .rubocop_todo.yml TODO docs/
                          lib/data/])
    end
  end
  Dir.glob("frontend/dist/*").each { |f| spec.files << f }
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "base64"
  spec.add_dependency "glossarist", "~> 2.14"
  spec.add_dependency "isodoc-i18n", "~> 1.5"
  # The native (kaleidl-rs) labeling engine: Kaleidl::Engine over a
  # Hash content tree and a Hash profile.
  spec.add_dependency "kaleidl", "~> 0.1.12"
  spec.add_dependency "liquid", "~> 5.14"
  spec.add_dependency "lutaml", "~> 0.12.20"
  spec.add_dependency "metanorma-core", "~> 0.2.7"
  spec.add_dependency "metanorma-mirror", "~> 1.0"
  spec.add_dependency "mml", "~> 2.4"
  spec.add_dependency "mn-requirements", ">= 0.2.1"
  spec.add_dependency "moxml", "~> 0.6.55"
  spec.add_dependency "plurimath", "~> 0.12.1"
  spec.add_dependency "pubid", "~> 2.0.3"
  spec.add_dependency "relaton", "~> 3.1.30"
  spec.add_dependency "semalume", "~> 0.1"
  spec.add_dependency "sts", "~> 0.6.15"
end
