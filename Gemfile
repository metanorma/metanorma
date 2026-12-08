Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

gem "isodoc-i18n", github: "metanorma/isodoc-i18n", branch: "main"
gem "metanorma-plugin-lutaml", github: "metanorma/metanorma-plugin-lutaml", branch: "main"
gem "kaleidl", "~> 0.1"

eval_gemfile("Gemfile.devel") rescue nil
