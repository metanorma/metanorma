# frozen_string_literal: true

# Dumps the Ceradoc semantic XML assembly stages for a source document:
# the raw model serialization and the semantic XML after the pure
# content-hash identifier pass.
#
#   BUNDLE_GEMFILE=/tmp/mn-parity/Gemfile \
#     bundle exec ruby script/ceradoc_stages.rb DOCUMENT.adoc OUTDIR

require "fileutils"

source = ARGV[0] or abort "usage: bundle exec ruby script/ceradoc_stages.rb DOCUMENT.adoc OUTDIR"
outdir = ARGV[1] or abort "usage: ... OUTDIR"
FileUtils.mkdir_p(outdir)

require "metanorma"

outdir = File.expand_path(outdir)
type = (ENV["CERADOC_TYPE"] || "iso").to_sym
file = File.read(source, encoding: "utf-8").gsub("\r\n", "\n")
require "metanorma-#{type}"
root_class = Metanorma::Ceradoc.root_class_for(type)

core = Metanorma::Ceradoc::Source.parse(
  file, base_dir: File.dirname(File.expand_path(source)), resolve_includes: true,
)
node = Metanorma::Ceradoc::AttributeNode.from_document(
  core, filename: source, backend: type, output_dir: outdir, novalid: true,
)
converter = Metanorma::Ceradoc::SemanticConverter.for(type, node)
root = Metanorma::Ceradoc::Builder.build(
  core, root_class: root_class, converter: converter, node: node,
)
File.write(File.join(outdir, "ceradoc-model.xml"), root.to_xml)

semantic = Metanorma::Ceradoc::SemanticXml.new(converter)
File.write(File.join(outdir, "ceradoc-precleanup.xml"),
           semantic.serialize(root).to_xml)
File.write(File.join(outdir, "ceradoc-semantic.xml"), semantic.build(root))
