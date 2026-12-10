Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

gem "canon", "~> 0.3.122"
gem "debug"
gem "lutaml-store", "~> 0.3.11"
gem "metanorma-iho"
gem "metanorma-iso"
gem "metanorma-oiml", "~> 0.1"
gem "mnconvert"
gem "pry"
gem "rake", "~> 13.0"
gem "rspec", "~> 3.0"
gem "rspec-command", "~> 1.0"
gem "rubocop", "~> 1"
gem "rubocop-performance"
gem "rubocop-rake"
gem "rubocop-rspec"
gem "sassc-embedded", "~> 1"
gem "simplecov", "~> 0.15"

begin
  eval_gemfile("Gemfile.devel")
rescue StandardError
  nil
end
