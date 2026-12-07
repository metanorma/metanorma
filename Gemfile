
source "https://rubygems.org"

gemspec

gem "isodoc", github: "metanorma/isodoc", branch: "main"
gem "kaleidl", github: "kaleidl/kaleidl", branch: "main"
gem "metanorma-cc"
gem "metanorma-core", "~> 0.2.7"
gem "metanorma-iec", github: "metanorma/metanorma-iec", branch: "main"
gem "relaton-render", "~> 3.0"
gem "metanorma-iso", github: "metanorma/metanorma-iso",
                     branch: "feat/theme-logo-records"
gem "metanorma-itu", github: "metanorma/metanorma-itu", branch: "main"
gem "metanorma-mirror", "~> 1.0", github: "metanorma/metanorma-mirror", branch: "main"
gem "metanorma-ogc", github: "metanorma/metanorma-ogc", branch: "main"
gem "metanorma-jis", "~> 1.2.9"
gem "metanorma-m3aawg", "~> 2.2.10"
gem "metanorma-oiml", "~> 0.1.8"
gem "metanorma", "~> 2.5"
gem "metanorma-plateau", "~> 1.3.9"
gem "metanorma-standoc", "~> 3.5.42"
gem "metanorma-taste", "~> 1.1.31"
gem "plurimath", "~> 0.11"
gem "pubid", "~> 2.0"

if ENV["METANORMA_CI_EDGE"]
  gem "canon", github: "lutaml/canon", branch: "main"
  gem "mml", github: "plurimath/mml", branch: "main"
elsif ENV["METANORMA_DEV_LOCAL"]
  gem "canon", path: "../../lutaml/canon"
  gem "mml", path: "../../plurimath/mml"
end

gem "nokogiri"
gem "leptris", "~> 1.9"
gem "lutaml-model", "~> 0.8.211"
gem "omml", "~> 0.2.6"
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
