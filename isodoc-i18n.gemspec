require_relative "lib/isodoc/i18n/version"

Gem::Specification.new do |spec|
  spec.name          = "isodoc-i18n"
  spec.version       = IsoDoc::I18n::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "isodoc-i18n "
  spec.description   = <<~DESCRIPTION
    Internationalisation for Metanorma rendering
  DESCRIPTION

  spec.homepage      = "https://github.com/metanorma/isodoc-i18n"
  spec.license       = "BSD-2-Clause"

  spec.bindir        = "bin"
  spec.require_paths = ["lib"]
  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features|bin|.github)/}) \
    || f.match(%r{Rakefile|bin/rspec})
  end
  spec.required_ruby_version = Gem::Requirement.new(">= 3.2.0")

  spec.add_dependency "base64", ">= 0.1.0"
  spec.add_dependency "htmlentities", "~> 4.3.4"
  spec.add_dependency "japanese_calendar"
  spec.add_dependency "liquid", "~> 5.14"
  spec.add_dependency "metanorma-utils", "~> 2.0" # contenthash (2.0.0+) required by isodoc 3.7.23+
  # rhoella-cldr is the sealed CLDR data package rhoella reads; both are
  # declared because the ordinal/calendar paths address the package
  # directly (the CLDR engine retirement, metanorma/isodoc#949).
  # rhoella 0.3 is the first line whose platform builds locate that package
  # without an explicit data path (rhoella/rhoella#57).
  spec.add_dependency "rhoella", "~> 0.3"
  spec.add_dependency "rhoella-cldr", "~> 0.1"
  spec.add_dependency "roman-numerals"

  spec.add_development_dependency "debug"
  spec.add_development_dependency "canon", "~> 0.3"
  spec.add_development_dependency "guard", "~> 2.14"
  spec.add_development_dependency "guard-rspec", "~> 4.7"
  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.6"
  spec.add_development_dependency "rubocop", "~> 1"
  spec.add_development_dependency "rubocop-performance"
  spec.add_development_dependency "simplecov", "~> 0.15"
  spec.add_development_dependency "timecop", "~> 0.9"
  spec.add_development_dependency "webmock"
  # spec.metadata["rubygems_mfa_required"] = "true"
  spec.metadata["rubygems_mfa_required"] = "true"
end
