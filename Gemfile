Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

gem "moxml", github: "lutaml/moxml", branch: "main"

gem "rubocop-rake"
gem "rubocop-rspec"

eval_gemfile("Gemfile.devel") rescue nil
