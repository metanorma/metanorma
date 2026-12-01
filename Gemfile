# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in metanorma-document.gemspec
gemspec

# TEMPORARY branch pins so the Html/Mirror specs (which render flavor
# documents) resolve against the new canonical homes during the
# model-ownership migration. standoc#1232, itu#832, core#18 and isodoc#825
# merged and now track main. Still pinned until their PRs reach main:
#   - iso: #1618 merged into the feat/sts-transformer-architecture stack,
#     not main; flip once that stack lands on main
# gem "glossarist", "~> 2.13"
gem "isodoc", github: "metanorma/isodoc", branch: "main"
# TEMPORARY pin: the Html::Labeller labels: kwarg ships on main (ladl#7);
# flip to "~> 0.2" when released
gem "kaleidl", github: "kaleidl/kaleidl", branch: "main"
gem "metanorma-cc"
# The cc flavor's isodoc chain requires relaton/render; declared ahead
# of the flavor gems so its lib path precedes the flavor gems' legacy
# lib/relaton/render shadow copies (the #219 strip loads the cc flavor
# in-process for its theme home).
gem "metanorma-core", "~> 0.2.7" # published flavor/taste table (metanorma-core#18)
gem "metanorma-iec", github: "metanorma/metanorma-iec", branch: "main"
gem "relaton-render", "~> 3.0"
# TEMPORARY pin: the logo records schema wave — the iso theme yamls and
# the cover renderer cutover (metanorma-iso coordinated PR) live on that
# branch; flip to main once it merges.
gem "metanorma-iso", github: "metanorma/metanorma-iso",
                     branch: "feat/theme-logo-records"
gem "metanorma-itu", github: "metanorma/metanorma-itu", branch: "main"
gem "metanorma-mirror", "~> 1.0", github: "metanorma/metanorma-mirror", branch: "main"
gem "metanorma-ogc", github: "metanorma/metanorma-ogc", branch: "main"
# Theme homes (metanorma-document#219): the elf/enosema/swf and
# pdfa/wmo themes live in the metanorma-taste data dirs (registered
# as single-theme homes at boot by metanorma-taste itself, >= 1.1.30) and
# the jis/m3aawg/plateau themes in their flavor gems; the dev bundle
# needs the homing versions for the matrix render legs. oiml is a
# proper flavor: its theme home is the metanorma-oiml gem
# (lib/metanorma/oiml/themes/oiml/, registered at gem load) >= 0.1.8.
gem "metanorma-jis", "~> 1.2.9"
gem "metanorma-m3aawg", "~> 2.2.10"
gem "metanorma-oiml", "~> 0.1.8"
# The m3aawg flavor gem requires the metanorma umbrella at load
# (lib/metanorma-m3aawg.rb); the matrix spec's render leg needs it.
gem "metanorma", "~> 2.5"
gem "metanorma-plateau", "~> 1.3.9"
gem "metanorma-taste", "~> 1.1.30"
# TEMPORARY pin: svgmap/imagemap/columnbreak section wiring
gem "metanorma-standoc", github: "metanorma/metanorma-standoc", branch: "main"
gem "plurimath", "~> 0.11"
gem "pubid", "~> 2.0"
# rhoella 0.1.x is on rubygems (0.1.2 current): the TEMPORARY git pin
# and its drop-on-publish note (PR #211) are retired.

# Dependency sources. Default (no env vars): released gems, exactly the
# contract downstream users get — CI and local dev must test that.
# METANORMA_CI_EDGE=1   -> track upstream main branches (bleeding-edge CI).
# METANORMA_DEV_LOCAL=1 -> sibling checkouts on the author's machine.
if ENV["METANORMA_CI_EDGE"]
  gem "canon", github: "lutaml/canon", branch: "main"
  gem "mml", github: "plurimath/mml", branch: "main"
elsif ENV["METANORMA_DEV_LOCAL"]
  gem "canon", path: "../../lutaml/canon"
  gem "mml", path: "../../plurimath/mml"
end

gem "nokogiri"
# 0.8.20 yanked; keep the lock below it (github/path pins above override)
# 0.8.20 was yanked; 0.8.22+ pairs with moxml 0.5 whose preferred
# adapter is leptris (fastest on every measured op per lutaml/moxml#96)
gem "leptris", "~> 1.9"
# the json 3.0 to_json fix (lutaml-model#769) ships in the released line
# (GeneratorOptions filter, >= 0.8.103) — the fleet convention floors at
# the latest patch
gem "lutaml-model", "~> 0.8.164"
# 0.2.6 (2026-09-08) carries the moxml-0.5 range (plurimath/omml#11)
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
# monogem lockstep pair (α3–α6 were yanked; α14 is the current pairing)
gem "relaton", "~> 3.0"
