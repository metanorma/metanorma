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
gem "moxml", github: "lutaml/moxml", tag: "v0.6.105"
# LutaML main contains #2170 declared-model/map_all child hydration fix (0.12.86 pending).
gem "lutaml", github: "lutaml/lutaml", ref: "a217de15953773f1e63a68b6632d1a338f22e02c"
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
gem "vcr", "~> 6.1.0"
gem "webmock"

eval_gemfile("Gemfile.devel") rescue nil
