# Ractor component audit — pass 1: dependency closure inventory

Method: parse `Gemfile.lock` GEM specs (name + dependency edges); walk the
transitive closure from metanorma's 43 runtime dependencies (gemspec);
everything unreachable is dev/test-only.

## Numbers

- lock gems: 230
- runtime closure: 179
- excluded (dev/test): 52

### Excluded gems (dev/test only)

`ast claricle-qr coderay crack debug docile erb formatador google-protobuf
guard guard-compat guard-rspec hashdiff irb language_server-protocol
lint_roller listen lumberjack method_source nenv notiffany openssl parser pp
prettyprint pry rake rb-fsevent rb-inotify rbs rdoc regexp_parser rspec
rspec-core rspec-expectations rspec-mocks rspec-support rubocop rubocop-ast
rubocop-performance rubocop-rake rubocop-rspec ruby-progressbar sass-embedded
sassc-embedded shellany simplecov simplecov-html simplecov_json_formatter
timecop vcr webmock`

### Closure groups

- XML/model: moxml leptris lutaml nokogiri
- parsing: asciidoctor liquid parsanol pubid plurimath crass addressable
  ebnf parslet racc
- i18n/data: rhoella rhoella-cldr glossarist isoics japanese_calendar
- biblio: relaton mechanize algolia ferrum graphql-client graphql rdf
  rdf-turtle rdf-xsd rdf-aggregate-repo shacl json-ld sparql sparql-client
  bibtex-ruby niso-jats
- fonts: fontist fontisan excavate omnizip
- validation: svg_conform png_conform sts
- rendering: uniword mn2pdf semalume
- numerics/units: plurimath amath asciiunits unitsml unitsdb umath
- misc: thor canon vectory postsvg emfsvg unibuf cabriolet w3c_api iana-ish
  (ieee-idams, gb-agencies), etc.

Pass log: written pass 1; next read-and-audit.
