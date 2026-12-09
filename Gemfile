Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

gem "gem-release"
gem "metanorma-document", "~> 0.5.11"
gem "metanorma-standoc", "~> 3.5.26"
gem "rake", "~> 13.0"
gem "rspec", "~> 3.6"
gem "rubocop", "~> 1"
gem "rubocop-performance"
gem "simplecov", "~> 0.15"

group :development, :test do
  gem "rubocop-rake"
  gem "rubocop-rspec"
end

eval_gemfile("Gemfile.devel") rescue nil
