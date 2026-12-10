source "https://rubygems.org"

gemspec

gem "isodoc", github: "metanorma/isodoc", branch: "main"
gem "kaleidl", github: "kaleidl/kaleidl", branch: "main"
gem "metanorma", "~> 2.5"
gem "metanorma-cc"
gem "metanorma-iec", github: "metanorma/metanorma-iec", branch: "main"
gem "metanorma-iso", github: "metanorma/metanorma-iso",
                     branch: "feat/theme-logo-records"
gem "metanorma-itu", github: "metanorma/metanorma-itu", branch: "main"
gem "metanorma-jis", "~> 1.2.9"
gem "metanorma-m3aawg", "~> 2.2.10"
gem "metanorma-mirror", github: "metanorma/metanorma-mirror", branch: "main"
gem "metanorma-ogc", github: "metanorma/metanorma-ogc", branch: "main"
gem "metanorma-oiml", "~> 0.1.8"
gem "metanorma-plateau", "~> 1.3.9"
gem "metanorma-standoc", "~> 3.5.42"
gem "metanorma-taste", "~> 1.1.31"
gem "nokogiri"
gem "rake", "~> 13.0"
gem "rdoc"
gem "rspec", "~> 3.0"
gem "rubocop"
gem "rubocop-performance"
gem "rubocop-rake"
gem "rubocop-rspec"

gem "benchmark-ips"
gem "concurrent-ruby", "~> 1.3"
gem "simplecov", require: false

if ENV["METANORMA_CI_EDGE"]
  gem "canon", github: "lutaml/canon", branch: "main"
  gem "mml", github: "plurimath/mml", branch: "main"
elsif ENV["METANORMA_DEV_LOCAL"]
  gem "canon", path: "../../lutaml/canon"
  gem "mml", path: "../../plurimath/mml"
end
