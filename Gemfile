source "https://rubygems.org"

gemspec

# The consolidated metanorma gem carries the metanorma-standoc, isodoc,
# metanorma-core and metanorma-utils bodies; the retired entries left the
# bundle with the fold.
gem "metanorma", "~> 3.5.54"
gem "metanorma-cc", github: "metanorma/metanorma-cc", branch: "main"
gem "metanorma-iec", github: "metanorma/metanorma-iec", branch: "main"
gem "metanorma-ieee", github: "metanorma/metanorma-ieee", branch: "main"
# Released flavors whose post-migration versions are still publishing
# resolve through their migrated chore branches for now.
gem "metanorma-iso", "~> 3.5.58"
gem "metanorma-itu", github: "metanorma/metanorma-itu", branch: "main"
gem "metanorma-jis", github: "metanorma/metanorma-jis", branch: "main"
gem "metanorma-m3aawg", github: "metanorma/metanorma-m3aawg", branch: "main"
gem "metanorma-mirror", github: "metanorma/metanorma-mirror", branch: "main"
gem "metanorma-ogc", github: "metanorma/metanorma-ogc", branch: "main"
gem "metanorma-oiml", "~> 0.1.8"
gem "metanorma-pdfa", "~> 0.1"
gem "metanorma-plateau", github: "metanorma/metanorma-plateau", branch: "chore/metanorma-3-0-floor"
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
