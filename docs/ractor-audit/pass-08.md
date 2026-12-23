# Ractor component audit — pass 8: relevance map (metanorma references)

Substring file counts in metanorma `lib/` for risky closure gems (counts are
indicative; some substrings are noisy — e.g. "sts" matches many words):

`lutaml:505 moxml:55 asciidoctor:52 liquid:49 relaton:138 unitsml:37
htmlentities:31 pubid:20 mml:18 vectory:18 leptris:14 uuidtools:12
fontist:11 plurimath:10 rhoella:10 mn2pdf:8 html2doc:8 svg_conform:5
kaleidl:5 glossarist:5 png_conform:4 concurrent:4 semalume:3
addressable:6 sterile:2 rhoella-cldr:... japanese_calendar:1 isoics:2
crass:1 uniword:1 sts:198(noisy) unitsdb:0 amath:0 asciiunits:0`

- **Heavily referenced (compile path)**: lutaml, moxml, asciidoctor, liquid,
  relaton, unitsml, htmlentities, pubid, mml, vectory, leptris, uuidtools,
  fontist, plurimath, rhoella, mn2pdf, html2doc, svg_conform, kaleidl,
  glossarist, png_conform, concurrent, semalume, addressable, sterile,
  japanese_calendar, isoics, crass, uniword.
- **Not directly referenced from metanorma**: unitsdb, amath, asciiunits
  (transitive via unitsml/plurimath), plus the relaton-network chain
  (mechanize, algolia, ferrum, graphql-client, rdf, sparql...).
- Therefore the biggest relevance clusters are: lutaml/moxml/leptris (model &
  XML), asciidoctor (parse), liquid (templates), relaton (biblio), unitsml/
  mml/plurimath/vectory (units/math/vector), pubid, fontist, and the
  legacy htmlentities/uuidtools/html2doc.

Pass log: written pass 8 (audited pass 7); next read-and-audit.
