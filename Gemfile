Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

gem "canon"
gem "debug"
gem "guard", "~> 2.14"
gem "guard-rspec", "~> 4.7"
gem "isodoc-i18n", github: "metanorma/isodoc-i18n", branch: "main"
gem "kaleidl", "~> 0.1"
gem "metanorma"
gem "metanorma-plugin-lutaml", github: "metanorma/metanorma-plugin-lutaml", branch: "main"
gem "rake", "~> 13.0"
gem "rspec", "~> 3.6"
gem "rubocop", "~> 1"
gem "rubocop-performance"
gem "rubocop-rake"
gem "rubocop-rspec"
gem "sassc-embedded", "~> 1"
gem "simplecov", "~> 0.15"
gem "timecop", "~> 0.9"

eval_gemfile("Gemfile.devel") rescue nil
