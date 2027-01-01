Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

gem "canon", "~> 0.3"
# Optional QR-code inline macro dependency (lazy require in
# lib/metanorma/converter/macros_inline.rb); not a runtime dependency.
gem "claricle-qr", "~> 0.1"
gem "debug"
gem "guard", "~> 2.14"
gem "guard-rspec", "~> 4.7"
# Temporary, remove before merge: the WMO label profile's subfigure numbering is
# not in a metanorma-taste release yet. The release that has it becomes the
# gemspec's minimum version in place of this line.
gem "metanorma-taste", github: "metanorma/metanorma-taste", branch: "ra/metanorma-taste-299-x1"
gem "moxml", github: "lutaml/moxml", branch: "main"
# Spec-only: the spec suite reads rendered HTML/DOCX output with Nokogiri and
# runs the Nokogiri parity harness; not a runtime dependency.
gem "nokogiri", "~> 1.19"
gem "openssl"
gem "rake"
gem "rspec", "~> 3.6"
gem "rubocop", "~> 1"
gem "rubocop-performance"
gem "rubocop-rake"
gem "rubocop-rspec"
gem "sassc-embedded", "~> 1"
gem "simplecov", "~> 0.15"
gem "timecop", "~> 0.9"
# Flavor gems (metanorma-iso, metanorma-gb) depend on tokenizer; the Ractor
# seal spec exercises its constants in a worker.
gem "tokenizer", "~> 0.3"
gem "vcr", "~> 6.1.0"
gem "webmock"

eval_gemfile("Gemfile.devel") rescue nil
