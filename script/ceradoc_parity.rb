# frozen_string_literal: true

# Ceradoc presentation-XML parity probe.
#
#   bundle exec ruby script/ceradoc_parity.rb path/to/document.adoc
#
# Compiles the same source through the legacy Asciidoctor front end and the
# opt-in Ceradoc front end, then compares the generated presentation XML
# byte for byte. Use it against mn-samples-iso while the Ceradoc model path
# is brought to parity.

require "fileutils"
require "tmpdir"

source = ARGV[0] or abort "usage: bundle exec ruby script/ceradoc_parity.rb DOCUMENT.adoc"
File.file?(source) or abort "not a file: #{source}"

require "metanorma"

def compile_presentation(source, output_dir, frontend)
  require "fileutils"
  FileUtils.mkdir_p(output_dir)
  compile = Metanorma::Compile.new
  options = {
    type: :iso,
    extension_keys: [:presentation],
    output_dir: output_dir,
    agree_to_terms: true,
    install_fonts: false,
    novalid: true,
    base_dir: File.dirname(File.expand_path(source)),
  }
  options[:frontend] = frontend if frontend
  compile.compile(File.expand_path(source), **options)
  File.join(output_dir, File.basename(source, ".*") + ".presentation.xml")
end

Dir.mktmpdir("ceradoc-parity") do |dir|
  legacy = compile_presentation(source, File.join(dir, "legacy"), nil)
  begin
    ceradoc = compile_presentation(source, File.join(dir, "ceradoc"), :ceradoc)
  rescue StandardError => e
    warn "ceradoc compile failed: #{e.class}: #{e.message}"
    exit 1
  end

  legacy_xml = File.read(legacy)
  ceradoc_xml = File.read(ceradoc)
  if legacy_xml == ceradoc_xml
    puts "identical: #{source}"
  else
    legacy_lines = legacy_xml.lines
    ceradoc_lines = ceradoc_xml.lines
    offset = (0...[legacy_lines.size, ceradoc_lines.size].min).find do |i|
      legacy_lines[i] != ceradoc_lines[i]
    end
    offset ||= [legacy_lines.size, ceradoc_lines.size].min
    warn "differs at line #{offset + 1}"
    warn "legacy:  #{legacy_lines[offset].to_s.strip}"
    warn "ceradoc: #{ceradoc_lines[offset].to_s.strip}"
    exit 1
  end
end
