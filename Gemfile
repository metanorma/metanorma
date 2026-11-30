Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec
gem "metanorma-mirror", "~> 1.0"

# Pin: update units (metanorma-document#122); return to "~> 0.5" once it is released.
gem "metanorma-document", github: "metanorma/metanorma-document",
                          ref: "b2d7d50b4b1dbb85daa02387dcfb60a745960185"
gem "isodoc", "~> 3.7"
# relaton 3.0.0.pre.alpha.1 from rubygems called the removed pubid
# base_identifier; the fix (db9840bdf) shipped in the 3.0.0.pre.alpha.4
# release. Prefer the released gem over a git pin: relaton main has since
# moved to lutaml-store ~> 0.3, which conflicts with glossarist 2.14's
# lutaml-store ~> 0.2.0 and makes this bundle unresolvable.
gem "parsanol", "~> 1.5"
gem "relaton", "~> 3.1", ">= 3.1.14"
gem "pubid", "~> 2.0" # 2.0.3+: edition-2 iso artifact

gem "metanorma-plugin-lutaml", "~> 0.7"

eval_gemfile("Gemfile.devel") rescue nil

gem "metanorma-utils", "~> 2.0.15" # 2.0.15: the noko seam through Moxml.fragment (utils#71)
gem "moxml", github: "lutaml/moxml", branch: "main" # GcBudget (utils#54) + the array-join asciidoctor table cell buffer (utils#55/#56); 2.0.9+ adds the noko_html/AnchorRanges/UUID/encoder perf work

gem "svg_conform", "~> 0.2.6" # 0.2.6 ships the corrected metadata


# >= 1.2.5: the require-time Lutaml::Model::Config.configure hijack is
# gone (lutaml/ogc-gml#36) - requiring ogc-gml no longer switches the
# process's global XML adapter, so UnitsML -> MathML keeps the host
# lane's namespace declarations (the 1.2.3/1.2.4 pin reason).
gem "ogc-gml", ">= 1.2.5"

# >= 0.8.195: the namespace collector's merge-once optimization keyed
# on member class, dropping a nested model's namespace declaration when
# a value-divergent sibling shared the parent - the UnitsML <math>
# xmlns loss on the leptris lane (lutaml/lutaml-model#1268, fixed
# #1269).
gem "lutaml-model", ">= 0.8.195"
