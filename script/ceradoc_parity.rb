#!/usr/bin/env ruby
# frozen_string_literal: true

# Corpus parity gate for the model front end.
#
#   bundle exec ruby script/ceradoc_parity.rb [options] PATH...
#
# A PATH is an .adoc source, a directory (the .adoc files under it whose
# header declares a Metanorma class/flavor, searched under sources/ when
# present), or a glob. Each document is compiled through the legacy
# Asciidoctor front end and the opt-in model front end (frontend: :model:
# AsciiDoc -> Ceradoc CoreModel -> Metanorma::Document model -> XML), and
# the selected XML outputs are compared byte for byte.
#
# Prints IDENTICAL / DIFFERS (first differing line, line counts) per
# document and format, then a summary table. Exits non-zero on any
# difference or compile error.
#
# See script/ceradoc_parity.md for the verification gate protocol, the
# corpora, the baseline modes and the normalization policy.

require "fileutils"
require "optparse"
require "tmpdir"

module CeradocParity
  FORMATS = {
    "semantic" => { key: :xml, suffix: ".xml" },
    "presentation" => { key: :presentation,
                        suffix: ".presentation.xml" },
  }.freeze
  VERSION = /\A\d[\w.-]{0,63}\z/
  FLAVOR_PATH = %r{/mn-samples-([a-z0-9]+)/}
  GLOB = /[*?\[\]{}]/
  NORMALIZATIONS = %w[ids canonical].freeze
  GENERATED_ID = /_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/

  module_function

  def run(argv)
    opts, paths = options(argv)
    require "metanorma"
    sources = expand(paths)
    puts "Baseline: #{opts[:baseline]} " \
         "(legacy = no frontend; candidate = frontend: :model)"
    puts "Comparing: #{opts[:compare].join(', ')}"
    puts "Normalisation: #{opts[:normalize].empty? ? 'none (strict bytes)' : opts[:normalize].join(', ')}"
    results = Dir.mktmpdir("ceradoc-parity") do |root|
      sources.each_with_index.flat_map do |source, index|
        opts[:compare].map do |format|
          check(source, index, format, opts, root)
        end
      end
    end
    report(results)
    results.all? { |result| result[:status] == :identical } ? 0 : 1
  end

  def options(argv)
    opts = {
      flavor: nil,
      baseline: "current",
      compare: %w[semantic presentation],
      normalize: [],
    }
    parser = OptionParser.new do |p|
      p.banner = "Usage: bundle exec ruby script/ceradoc_parity.rb " \
                 "[options] PATH..."
      p.separator ""
      p.separator "PATH is an .adoc file, a directory, or a glob."
      p.separator ""
      p.on("--flavor=FLAVOR",
           "Override the document class/flavor (default: header " \
           ":mn-document-class:/:flavor:, then mn-samples path hint)") do |v|
        opts[:flavor] = v
      end
      p.on("--compare=FORMATS",
           "XML to compare: both, semantic, presentation, or a " \
           "comma-separated list (default: both)") do |v|
        opts[:compare] = parse_compare(v)
      end
      p.on("--baseline=MODE",
           "Baseline toolchain: current, gem:VERSION, or docker " \
           "(default: current)") do |v|
        opts[:baseline] = v
      end
      p.on("--normalize=LIST",
           "Declared normalisations applied before comparing: ids " \
           "(generated UUID ids replaced by first-appearance placeholders), " \
           "canonical (structural canonical form: sorted attributes, " \
           "whitespace-only text dropped, text whitespace collapsed); " \
           "default none (strict byte comparison)") do |v|
        opts[:normalize] = parse_normalize(v)
      end
      p.on("-h", "--help", "Show this help") do
        puts p
        exit 0
      end
    end
    paths = parser.parse(argv)
    usage_error("usage: ceradoc_parity.rb [options] PATH...") if paths.empty?
    validate_baseline!(opts[:baseline])
    [opts, paths]
  rescue OptionParser::ParseError => e
    usage_error("ceradoc_parity: #{e.message}")
  end

  def parse_compare(value)
    values = value.split(",").map(&:strip).reject(&:empty?)
    values = %w[semantic presentation] if values == ["both"]
    unknown = values - FORMATS.keys
    usage_error("unknown --compare value(s): #{unknown.join(', ')}") \
      unless unknown.empty?
    usage_error("--compare must select at least one format") if values.empty?
    FORMATS.keys.select { |format| values.include?(format) }
  end

  def parse_normalize(value)
    values = value.split(",").map(&:strip).reject(&:empty?)
    return [] if values.empty? || values == ["none"]

    unknown = values - NORMALIZATIONS
    usage_error("unknown --normalize value(s): #{unknown.join(', ')}") \
      unless unknown.empty?
    NORMALIZATIONS.select { |name| values.include?(name) }
  end

  # Declared normalisations, never implicit: each is named on the command
  # line and reported in the run header. `ids` replaces generated UUID ids
  # (the `_<uuid>` placeholders both front ends mint randomly) with
  # first-appearance placeholders `_ID<n>`, per leg. `canonical` compares
  # a structural canonical form (parsed tree, attributes sorted, comments
  # dropped, whitespace-only text nodes dropped, text whitespace
  # collapsed) instead of raw bytes — the formatting whitespace of the two
  # front ends is not semantic. Run `ids` before `canonical`.
  def normalize(text, names)
    normalized = text
    normalized = normalize_ids(normalized) if names.include?("ids")
    normalized = canonical_xml(normalized) if names.include?("canonical")
    normalized
  end

  def normalize_ids(text)
    seen = {}
    text.gsub(GENERATED_ID) do |id|
      seen[id] ||= "_ID#{seen.size + 1}"
    end
  end

  def canonical_xml(text)
    require "moxml"
    out = +""
    canonical_emit(Moxml.parse(text, strict: false).root, out)
    out
  end

  def canonical_emit(node, out)
    return unless node.element?

    out << "<#{node.name}"
    node.attributes.sort_by { |attr| attr.name.to_s }.each do |attr|
      out << %( #{attr.name}="#{canonical_escape(attr.value)}")
    end
    out << ">\n"
    node.children.each do |child|
      if child.element?
        canonical_emit(child, out)
      elsif child.text?
        text = child.content.to_s.gsub(/\s+/, " ")
        next if text.strip.empty?

        out << canonical_escape(text) << "\n"
      end
    end
    out << "</#{node.name}>\n"
  end

  def canonical_escape(text)
    text.to_s.gsub("&", "&amp;").gsub("<", "&lt;")
        .gsub(">", "&gt;").gsub('"', "&quot;")
  end

  def validate_baseline!(mode)
    return if mode == "current"

    if mode.start_with?("gem:")
      version = mode.delete_prefix("gem:")
      usage_error("gem baseline needs a version: --baseline=gem:<version>") \
        if version.empty?
      usage_error("invalid gem baseline version: #{version}") \
        unless VERSION.match?(version)
      abort "baseline mode gem:#{version} is not implemented in this " \
            "runner yet; see script/ceradoc_parity.md (pin a separate " \
            "bundle for the released metanorma gem and run the legacy " \
            "front end there)"
    elsif mode == "docker"
      abort "baseline mode docker is not implemented in this runner yet; " \
            "see script/ceradoc_parity.md (run the official metanorma CI " \
            "image for the legacy baseline)"
    else
      usage_error("unknown --baseline mode #{mode.inspect}; expected " \
                  "current, gem:<version>, or docker")
    end
  end

  def usage_error(message)
    warn message
    exit 2
  end

  def expand(paths)
    files = paths.flat_map do |path|
      expanded = File.expand_path(path)
      if File.directory?(expanded)
        directory_sources(expanded)
      elsif GLOB.match?(expanded)
        Dir.glob(expanded).select { |file| File.file?(file) }.sort
      elsif File.file?(expanded)
        [expanded]
      else
        usage_error("no such file or directory: #{path}")
      end
    end.uniq
    usage_error("no documents matched") if files.empty?
    files.map { |file| File.expand_path(file) }
  end

  # A directory corpus is every .adoc under sources/ (or the directory
  # itself) that declares a Metanorma class/flavor in its header; a plain
  # directory of sources with no headers falls back to every .adoc file
  # (use --flavor for those).
  def directory_sources(dir)
    base = if File.directory?(File.join(dir, "sources"))
             File.join(dir, "sources")
           else
             dir
           end
    files = Dir.glob(File.join(base, "**", "*.adoc")).sort
    documents = files.select { |file| declared_flavor(file) }
    documents.empty? ? files : documents
  end

  def read(file)
    File.read(file, encoding: "utf-8").scrub
  end

  def declared_flavor(file)
    options = Metanorma::Input::Asciidoc.new.extract_metanorma_options(read(file))
    options[:type]&.strip
  rescue SystemCallError, ArgumentError
    nil
  end

  def flavor_for(source, override)
    return override if override

    declared = declared_flavor(source)
    return declared if declared && !declared.empty?

    hint = source[FLAVOR_PATH, 1]
    return hint if hint

    raise ArgumentError,
          "cannot determine flavor for #{source}; pass --flavor=FLAVOR"
  end

  def check(source, index, format, opts, root)
    spec = FORMATS.fetch(format)
    result = { source: source, flavor: nil, format: format }
    begin
      result[:flavor] = flavor_for(source, opts[:flavor])
      legacy_dir = File.join(root, "#{index}-#{format}", "legacy")
      model_dir = File.join(root, "#{index}-#{format}", "model")
      compile(source, legacy_dir, result[:flavor], nil, spec[:key])
      compile(source, model_dir, result[:flavor], :model, spec[:key])
      legacy = File.read(output_path(source, legacy_dir, spec[:suffix]))
      candidate = File.read(output_path(source, model_dir, spec[:suffix]))
      result[:raw_identical] = legacy == candidate
      compare(result, normalize(legacy, opts[:normalize]),
              normalize(candidate, opts[:normalize]))
    rescue StandardError, SystemExit => e
      result[:status] = :error
      result[:error] = e.is_a?(SystemExit) ? "compiler exited (#{e.status})" :
                                             "#{e.class}: #{e.message}"
    end
    result
  end

  def compile(source, output_dir, flavor, frontend, extension)
    FileUtils.mkdir_p(output_dir)
    compiler = Metanorma::Compile.new
    options = {
      type: flavor.to_sym,
      extension_keys: [extension],
      output_dir: output_dir,
      agree_to_terms: true,
      install_fonts: false,
      novalid: true,
      base_dir: File.dirname(File.expand_path(source)),
    }
    options[:frontend] = frontend if frontend
    compiler.compile(File.expand_path(source), **options)
    return if compiler.errors.empty?

    raise "compile reported errors: #{compiler.errors.join('; ')}"
  end

  def output_path(source, output_dir, suffix)
    stem = File.basename(source).sub(/\.[^.]*$/, "")
    path = File.join(output_dir, "#{stem}#{suffix}")
    File.exist?(path) or raise "missing output #{path}"
    path
  end

  def compare(result, legacy, candidate)
    result[:legacy_lines] = legacy.lines.size
    result[:candidate_lines] = candidate.lines.size
    if legacy == candidate
      result[:status] = :identical
      return result
    end

    legacy_lines = legacy.lines
    candidate_lines = candidate.lines
    common = [legacy_lines.size, candidate_lines.size].min
    first = (0...common).find do |i|
      legacy_lines[i] != candidate_lines[i]
    end
    first ||= common
    differing = (0...common).count { |i| legacy_lines[i] != candidate_lines[i] }
    differing += (legacy_lines.size - common) + (candidate_lines.size - common)
    result[:status] = :differs
    result[:first_line] = first + 1
    result[:legacy_line] = legacy_lines[first]&.chomp
    result[:candidate_line] = candidate_lines[first]&.chomp
    result[:differing_lines] = differing
    result
  end

  def report(results)
    results.each { |result| print_result(result) }
    puts
    print_summary(results)
  end

  def print_result(result)
    case result[:status]
    when :identical
      note = result[:raw_identical] == false ? " (normalised)" : ""
      puts "IDENTICAL #{display(result[:source])} [#{result[:format]}] " \
           "(#{result[:legacy_lines]} lines)#{note}"
    when :differs
      puts "DIFFERS   #{display(result[:source])} [#{result[:format]}] " \
           "first differing line #{result[:first_line]} " \
           "(legacy #{result[:legacy_lines]} lines, " \
           "candidate #{result[:candidate_lines]} lines, " \
           "#{result[:differing_lines]} differing lines)"
      puts "  legacy: #{clip(result[:legacy_line])}"
      puts "  model:  #{clip(result[:candidate_line])}"
    when :error
      puts "ERROR     #{display(result[:source])} [#{result[:format]}] " \
           "#{result[:error]}"
    end
  end

  def clip(line)
    text = line.to_s.strip
    text.size > 200 ? "#{text[0, 200]}..." : text
  end

  def display(source)
    prefix = "#{Dir.pwd}/"
    source.start_with?(prefix) ? source.delete_prefix(prefix) : source
  end

  def print_summary(results)
    rows = results.map do |result|
      detail = case result[:status]
               when :identical
                 "lines=#{result[:legacy_lines]}"
               when :differs
                 "first=#{result[:first_line]} " \
                   "legacy_lines=#{result[:legacy_lines]} " \
                   "candidate_lines=#{result[:candidate_lines]} " \
                   "differing=#{result[:differing_lines]}"
               else
                 "error=#{result[:error]}"
               end
      [display(result[:source]), result[:flavor].to_s, result[:format],
       result[:status].to_s.upcase, detail]
    end
    header = %w[Source Flavor Format Result Detail]
    widths = header.each_index.map do |i|
      ([header[i]] + rows.map { |row| row[i].to_s }).map(&:length).max
    end
    puts header.each_with_index.map { |h, i| h.ljust(widths[i]) }
               .join(" | ").rstrip
    rows.each do |row|
      puts row.each_with_index.map { |c, i| c.to_s.ljust(widths[i]) }
              .join(" | ").rstrip
    end
    counts = results.group_by { |result| result[:status] }
    identical = counts.fetch(:identical, []).size
    differs = counts.fetch(:differs, []).size
    errors = counts.fetch(:error, []).size
    puts
    puts "Summary: #{results.size} comparison(s): " \
         "#{identical} identical, #{differs} differ, #{errors} error"
  end
end

if $PROGRAM_NAME == __FILE__
  exit CeradocParity.run(ARGV)
end
