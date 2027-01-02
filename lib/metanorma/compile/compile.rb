# frozen_string_literal: true

require "digest"
require "fileutils"
require "tmpdir"
require "moxml"
require "htmlentities"
require "yaml"
require "fontist"
require "fontist/manifest"
require "metanorma-taste"
# Diagram and terminology plugins register their model front-end hooks
# (Ceradoc before_parse) when their gem entry loads, as their legacy
# Asciidoctor macros did. The consumer declares the plugins; a bare
# library install degrades to their absence rather than failing here.
%w(metanorma-plugin-glossarist metanorma-plugin-lutaml
   metanorma-plugin-plantuml).each do |plugin|
  begin
    require plugin
  rescue LoadError
    # absent: the plugin's directives are not registered
  end
end
require_relative "writeable"
require_relative "validator"
# metanorma-core defines Util without this gem's members, and a flavour
# reaches the compile legs without loading this gem's entry file: the
# namespace file is loaded here, so FontistHelper and FontWeights are
# registered on every path that compiles.
require_relative "../util"
require_relative "compile_options"
require_relative "../../metanorma/core"
require_relative "extract"
require_relative "../collection/sectionsplit/sectionsplit"
require_relative "../util/worker_pool"
require_relative "output_filename"
require_relative "output_filename_config"
require_relative "flavor"
require_relative "relaton_drop"
require_relative "render"
require_relative "semantic_document"
require_relative "phase_timer"
require_relative "ractor_seal"
require_relative "../validate/validation_abort"
require_relative "../presentation/document_handoff"

module Metanorma
  class Compile
    include Validator
    include CompileOptions
    include Flavor
    include Writeable

    DEFAULT_NUM_WORKERS = 3

    # Publish this class's own constants as shareable data for worker
    # Ractors; called from the main Ractor's seal step.
    def self.publish_ractor_state!
      Metanorma::Core::RactorPublication.publish_constants!(self, tolerant: true)
    end

    # @return [Array<String>]
    attr_reader :errors
    attr_reader :processor

    # @param log [Metanorma::Utils::Log, nil] the log this compile reports
    #   to, e.g. a collection's, so a flavor load that aborts lands in the
    #   caller's diagnostics; a fresh log when nil.
    # @param on_error [Symbol] :abort (default, the historical CLI
    #   contract: error-policy diagnostics abort the process and the
    #   report file is written next to the output) or :return (library
    #   contract: no process exit, no diagnostics file or console output;
    #   stage errors are recorded as diagnostics in +log+ and the caller
    #   inspects them, e.g. Metanorma::Compile::Contract).
    def initialize(log: nil, on_error: :abort)
      %i(abort return).include?(on_error) or
        raise ArgumentError, "on_error must be :abort or :return, got " \
                             "#{on_error.inspect}"
      @registry = Metanorma::Registry.instance
      @errors = []
      @fontist_installed = false
      @on_error = on_error
      @log = log || Metanorma::Utils::Log.new
    end

    # Main compile method that orchestrates the document conversion process
    # @param filename [String] path to the input file
    # @param options [Hash] compilation options
    def compile(filename, options = {})
      @retention_probe = ENV["METANORMA_RETENTION_PROBE"] == "1"
      @diagnostics_basename = nil
      @presentation_handoff_path = nil
      process_options!(filename, options)
      @timer = PhaseTimer.new(PhaseTimer.mode(options),
                              File.basename(filename))
      @processor = @registry.find_processor(options[:type].to_sym)
      remove_stale_json(filename, options)

      # Step 1: Generate Semantic XML
      semantic_result = @timer.time("semantic") do
        stage_guard(:parse, options) do
          generate_semantic_xml(filename, options)
        end
      end or return nil
      source_file, semantic = semantic_result
      retention_probe("semantic-generated") if @retention_probe
      # All lutaml macros have expanded by the end of conversion; the
      # plugin's retained XMI graphs (LRU-bounded, gigabytes for large
      # models) are dead weight for every later phase. Flush them.
      if defined?(Metanorma::Plugin::Lutaml::CacheRegistry)
        Metanorma::Plugin::Lutaml::CacheRegistry.clear_all
      end

      # Step 2: Determine which output formats to generate
      extensions = get_extensions(options)
      @extensions = extensions # Capture extensions for later access
      extensions or return nil

      # Step 3: Read the document's bibdata only when an output or option
      # consumes it. Parsing it is part of the :parse stage: malformed XML
      # input reaches its first parse here, not in generate_semantic_xml.
      # The bibdata may be nil, so the guard answers it wrapped.
      bibdata = nil
      if bibdata_required?(extensions, options)
        parsed = stage_guard(:parse, options) do
          [semantic_bibdata(semantic)]
        end or return nil
        bibdata = parsed.first
      end
      retention_probe("bibdata-rerooted") if @retention_probe
      output_paths = prepare_output_paths(filename, bibdata, options)
      @presentation_handoff_path = output_paths[:presentationxml]

      # Step 4: Extract information from Semantic XML if requested
      @timer.time("relaton/extract") do
        extract_information(semantic, bibdata, options)
      end

      # Step 5: Generate output formats from Semantic XML. The output
      # converters each build their own DOMs of the semantic XML;
      # collect this phase's temporaries first so they stack on the
      # live set, not on the converter phase's high-water mark.
      GC.start if Ractor.current == Ractor.main
      retention_probe("pre-outputs") if @retention_probe
      init_work_root(semantic, options)
      stage_guard(:presentation, options) do
        generate_outputs(
          source_file, semantic, bibdata, extensions, output_paths,
          options
        )
        true
      end or return nil
      retention_probe("outputs-written") if @retention_probe
    rescue Exception # rubocop:disable Lint/RescueException
      # an error (e.g. a validation abort) propagates out of this call:
      # the gate never masks it. $! would also hold an exception the
      # caller has already rescued, so it cannot tell the two apart.
      failed = true
      raise
    ensure
      if @presentation_handoff_path
        Metanorma::Presentation::DocumentHandoff
          .delete(@presentation_handoff_path)
      end
      teardown_work_root(options)
      @timer&.report
      clean_exit(options)
      failed or gate!(options)
    end

    # Stage-boundary retention probe (metanorma#748), enabled with
    # METANORMA_RETENTION_PROBE=1: one full GC, then the live slot
    # count and RSS - the numbers that tell which stage pins how much
    # of the document graph the marking passes walk.
    def retention_probe(step)
      GC.start if Ractor.current == Ractor.main
      rss = File.read("/proc/self/status")[/VmRSS:\s+(\d+)/, 1] rescue "?"
      warn format("[retention] %-22s live_slots=%-10d rss_kb=%s",
                  step, GC.stat[:heap_live_slots], rss)
    end

    # The work root hosts the output converters' shared asset store and
    # scratch directories for the duration of the build (isodoc#920). It
    # is keyed by the document's semantic XML, so identical documents
    # reuse the identical root and parallel documents never collide; the
    # converters derive no work paths of their own. `work_dir` overrides
    # the derivation, `keep_workdir` skips the teardown for debugging.
    def init_work_root(semantic, options)
      @work_root = options[:work_dir]
      derived = @work_root.nil?
      key = semantic.respond_to?(:digest) ? semantic.digest :
        Digest::SHA256.hexdigest(semantic.to_s)
      @work_root ||= File.join(
        Dir.tmpdir, "metanorma", "work-#{key}",
      )
      FileUtils.mkdir_p @work_root
      # a derived root is shared /tmp real estate like the converters'
      # scratch; a user-supplied work_dir is left with its own permissions
      FileUtils.chmod 0o777, @work_root if derived
      options[:workdir] = @work_root
      @work_root
    end

    def teardown_work_root(options)
      @work_root or return
      FileUtils.rm_rf @work_root unless options[:keep_workdir]
      @work_root = nil
    end

    def process_options!(filename, options)
      require_libraries(options)
      options = extract_options(filename, options)
      # Named before validation loads the flavor: a flavor gem that fails
      # to load aborts there, and clean_exit (ensure) then writes its
      # :parse Diagnostic, backtrace included, to diagnostics.json.
      @diagnostics_basename = diagnostics_basename(filename, options)
      validate_options!(options)
      options[:log] = @log
      options[:validation_gate] = :return if @on_error == :return
    end

    # A filename template names the JSON from the bibliographic data, which
    # is unknown until the run has parsed the document, so only the
    # source-derived name is removed up front.
    def remove_stale_json(filename, options)
      Array(options[:extension_keys]).include?(:json) or return
      options[:filename_template].nil? or return
      basename = filename.sub(/\.[^.]+$/, "")
      output = OutputFilename.new(basename, options[:output_dir], @processor)
      FileUtils.rm_f(output.with_extension("json"))
    end

    # <output_dir, else the source's dir>/<source basename>: the
    # diagnostics report is named after the source document.
    def diagnostics_basename(filename, options)
      dir = options[:output_dir] || File.dirname(filename)
      File.join(dir, File.basename(filename, ".*"))
    end

    # Writes <basename>.diagnostics.json and prints the diagnostics to
    # stderr. A run that failed before its options were processed has no
    # basename, and writes nothing.
    def clean_exit(options)
      @on_error == :return and return
      no_valid?(options) || @diagnostics_basename.nil? and return
      @log.write_diagnostics(@diagnostics_basename)
    end

    # The build gate, run after clean_exit has written the report: a
    # diagnostic whose policy resolves to error stops the build with a
    # non-zero exit. novalid builds are not gated. A compile created with
    # on_error: :return never aborts: its caller owns the diagnostics.
    def gate!(options)
      @on_error == :return and return
      no_valid?(options) || @diagnostics_basename.nil? and return
      failures = @log.gate_failures
      failures.empty? and return
      abort("\n\nFATAL ERRORS:\n\n" \
            "#{failures.map(&:message).join("\n\n")}")
    end

    # Runs one compile stage. A StandardError it raises becomes an
    # error-policy Diagnostic of +stage+ in the log, and the stage answers
    # nil: compile returns, the ensure path writes the report, and the
    # gate fails the build with a non-zero exit and no backtrace. The
    # error is re-raised whenever the gate would not fail on it (a
    # novalid build, a run without a report, or a diagnostic the log's
    # suppression rules drop or downgrade), so it is never swallowed.
    def stage_guard(stage, options)
      yield
    rescue StandardError => e
      stage_failed?(e, stage, options) or raise
      nil
    end

    def stage_failed?(err, stage, options)
      # In :return mode the caller receives the result, not a process
      # exit: a stage exception is always captured as an error-policy
      # diagnostic of its stage, even for a novalid build or a suppressed
      # diagnostic.
      if @on_error == :return
        # A validation stop already recorded its error-policy diagnostic
        # in the log; only an unexplained failure becomes an exception
        # diagnostic of this stage.
        unless err.is_a?(Metanorma::ValidationAbort) &&
            !@log.gate_failures.empty?
          @log.emit(Metanorma::Diagnostic.from_exception(err, stage:))
        end
        return true
      end
      no_valid?(options) || @diagnostics_basename.nil? and return false
      diagnostic = Metanorma::Diagnostic.from_exception(err, stage:)
      @log.emit(diagnostic)&.policy == "error"
    end

    def no_valid?(options)
      options[:novalid] || options[:no_valid] || options["novalid"]
    end

    # Step 1: Generate Semantic XML from input file
    # @param filename [String] input file path
    # @param options [Hash] compilation options
    # @return [Array, nil] tuple of [source_file, semantic_xml] or nil on failure
    def generate_semantic_xml(filename, options)
      case extname = File.extname(filename)
      when ".adoc" then process_input_document(filename, options)
      when ".xml" then process_input_xml(filename, options)
      else
        Util.log("[metanorma] Error: file extension #{extname} " \
                 "is not supported.", :error)
        nil
      end
    end

    # Whether any requested output or option reads the document's
    # bibdata (filename templates, Relaton/RXL export).
    def bibdata_required?(extensions, options)
      options[:filename_template] || options[:relaton] ||
        Array(extensions).include?(:rxl)
    end

    # The document's bibdata, re-rooted out of the full parsed DOM.
    # bibdata is a Node of the full-document DOM: keeping it pins the
    # whole DOM (gigabytes for large documents) for the entire output
    # phase, and its live slots are what every GC marking pass walks
    # (#748). Re-rooting it into its own tiny document, with the full
    # DOM local to this method, leaves that DOM collectable on return.
    def semantic_bibdata(semantic)
      doc = semantic.respond_to?(:document) ? semantic.document :
        Moxml.parse(semantic)
      reroot_bibdata(extract_relaton_metadata(doc))
    end

    # Step 2: Prepare output paths for generated files
    # Use default filename template if empty string is provided.
    #
    # @param filename [String] input file path
    # @param bibdata [Nokogiri::XML::Element] the bibliographic data element
    # @param options [Hash] compilation options
    # @return [Hash] paths for different output formats
    def prepare_output_paths(filename, bibdata, options)
      basename = if options[:filename_template].nil?
                   filename.sub(/\.[^.]+$/, "")
                 else
                   drop = RelatonDrop.new(bibdata)
                   config = OutputFilenameConfig.new(options[:filename_template])
                   config.generate_filename(drop)
                 end
      @output_filename = OutputFilename.new(
        basename, options[:output_dir], @processor
      )
      {
        xml: @output_filename.semantic_xml,
        orig_filename: filename,
        presentationxml: @output_filename.presentation_xml,
      }
    end

    # Step 4: Extract information from Semantic XML
    # @param semantic_xml [String] semantic XML content
    # @param options [Hash] compilation options
    def extract_information(semantic, bibdata, options)
      # Extract Relaton bibliographic data
      export_relaton_from_bibdata(bibdata, options) if options[:relaton]
      # Extract other components (sourcecode, images, requirements)
      if options[:extract]
        source = if semantic.respond_to?(:document)
                   semantic.document
                 elsif semantic.respond_to?(:to_xml)
                   semantic.to_xml
                 else
                   semantic
                 end
        Extract.extract(source, options[:extract], options[:extract_type])
      end
    end

    # Step 5: Generate output formats from Semantic XML
    # @param source_file [String] source file content
    # @param semantic_xml [String] semantic XML content
    # @param bibdata [Nokogiri::XML::Element] the bibliographic data element
    # @param extensions [Array<Symbol>] output formats to generate
    # @param output_paths [Hash] paths for output files
    # @param options [Hash] compilation options
    def generate_outputs(
      source_file, semantic, bibdata, extensions, output_paths, options
    )
      if extensions == %i(presentation)
        # Just generate presentation XML
        generate_presentation_xml(
          source_file, semantic, bibdata, output_paths, options
        )
      else
        # Generate multiple output formats with parallel processing
        generate_outputs_parallel(
          source_file, semantic, bibdata, extensions, output_paths, options
        )
      end
    end

    def process_input_adoc_hdr(file, options)
      hdr, rest = Metanorma::Input::Header.header(file)
      attrs = hdr.split("\n")
      options[:asciimath] and attrs << ":mn-keep-asciimath:"
      # The converter decides whether to validate from the document
      # attribute, not from the compile options: carry the caller's
      # no-valid request into the header so member compiles honour it.
      no_valid?(options) and attrs << ":novalid:"
      process_input_adoc_overrides(attrs, options)
      "#{attrs.join("\n")}\n\n#{rest}"
    end

    def process_input_adoc_overrides(attrs, options)
      supplied = options[:supplied_type]
      direct = supplied && Array(@processor&.short).include?(supplied.to_sym)
      if !direct &&
          Metanorma::TasteRegister.instance.available_tastes
            .include?(supplied)
        c = Metanorma::TasteRegister.get(supplied)
        c.process_input_adoc_overrides(attrs, options)
      else
        @processor.process_input_adoc_overrides(attrs, options)
      end
    end

    def process_input_document(filename, options)
      Util.log("[metanorma] Processing: document model input.", :info)
      file = read_file(filename)
      options[:model_attributes] = model_input_attributes(file, options)
      source = model_input_source(file, options)
      header_source = process_input_adoc_hdr(file, options)
      update_options_after_preprocessing(header_source, options)
      document = Metanorma::Input::Document.new
      model, converter = document.build(
        source, filename, @processor.converter_backend, options
      )
      semantic = SemanticDocument.new(header_source, model, converter)
      # Validate a disposable copy of the DOM in the parse stage. A
      # novalid compile leaves the DOM to be built on first use (the
      # presentation pass), so an XML-only output never builds one.
      unless converter.novalid || converter.in_isolated_conversion?
        document.validate_native(converter, semantic.native_document)
      end
      [header_source, semantic]
    end

    # The header slice adds `:novalid:` at the end
    # (`process_input_adoc_hdr`). Because Input::Header#header can
    # consume body lines up to the last blank line, that line can
    # become paragraph or reference text; feed the model the same source
    # (without the header attribute overrides, which the model merges into
    # its document attributes) so the model output carries the identical
    # document content.
    def model_input_source(file, options)
      return file unless no_valid?(options)

      header, rest = Metanorma::Input::Header.header(file)
      return file if header.nil?

      lines = header.split("\n")
      lines << ":novalid:"
      "#{lines.join("\n")}\n\n#{rest}"
    end

    # The document attributes the compile options and the active taste add
    # to the model front end: the model reads document attributes from the
    # parsed source (Ceradoc), so these are merged into the document model's
    # attribute node rather than written into the source text.
    def model_input_attributes(file, options)
      header, = Metanorma::Input::Header.header(file)
      original = header.to_s.split("\n")
      lines = original.dup
      options[:asciimath] and lines << ":mn-keep-asciimath:"
      no_valid?(options) and lines << ":novalid:"
      process_input_adoc_overrides(lines, options)
      baseline = header_line_attributes(original)
      header_line_attributes(lines).each_with_object({}) do |(name, value), attrs|
        attrs[name] = value if baseline[name] != value
      end
    end

    def header_line_attributes(lines)
      Array(lines).each_with_object({}) do |line, attrs|
        match = /\A:([^:]+):(?:[ \t]*(.*))?\z/.match(line.strip) or next
        attrs[match[1]] = match[2].to_s
      end
    end

    # need to update options, for any content added;
    # e.g. new attributes from Metanorma taste
    def update_options_after_preprocessing(file, options)
      new_options = { extension_keys: options[:extension_keys] }
      tempfile = Tempfile.new(["tmp", ".adoc"], encoding: "UTF-8")
      begin
        tempfile.write(file)
        tempfile.close
        new_options = extract_options(tempfile, new_options)
      ensure
        # close! unlinks now: a closed Tempfile whose finalizer only runs
        # at process exit would leave its file behind in the temp dir.
        tempfile.close!
      end
      new_options.compact!
      new_options.delete(:filename)
      options.merge!(new_options)
    end

    def process_input_xml(filename, _options)
      Util.log("[metanorma] Processing: Metanorma XML input.", :info)
      # TODO NN: this is a hack -- we should provide/bridge the
      # document attributes in Metanorma XML
      ["", read_file(filename)]
    end

    def read_file(filename)
      File.read(filename, encoding: "utf-8").gsub("\r\n", "\n")
    end

    # Returns a mapping of format types to file suffixes based on the
    # extensions that were determined during compilation.
    # This method is only available after compile() has been called and
    # reached Step 3 where extensions are finalized.
    #
    # @return [Hash] mapping of format symbols to file extensions
    #   e.g., { html: "html", doc: "doc", pdf: "pdf" }
    # @return [Hash] empty hash if extensions haven't been captured yet
    def output_format_mapping
      @extensions && @processor or return {}
      @extensions.each_with_object({}) do |ext, mapping|
        if @processor.output_formats[ext]
          mapping[ext] = @processor.output_formats[ext]
        end
      end
    end

    # The path this compile writes (or would write) +ext+ to, once output
    # paths are prepared; nil before that and for a format the flavor
    # does not offer. Mirrors process_ext's output naming, including the
    # harness formats (mko, json) that are not in the processor's own
    # table.
    def output_path(ext)
      suffix = @output_formats&.[](ext.to_sym) or return nil
      @output_filename&.with_extension(suffix)
    end

    def process_compile_dummy(flavor)
      file = Tempfile.new(%w(tmp .adoc))
      file.write <<~OUTPUT
        Document Title
        :flavor: #{flavor}
        :mn-output-extensions: xml, presentation

      OUTPUT
      file.close
      # The probe only enumerates messages; validation failures of the
      # synthetic document must not abort the listing (stricter flavors
      # otherwise exit before the messages are displayed).
      compile(file.path, agree_to_terms: true, no_valid: true)
    end

    def extract_log_messages(flavor)
      process_compile_dummy(flavor)
      @log.display_messages
    end
  end
end

require_relative "contract"
