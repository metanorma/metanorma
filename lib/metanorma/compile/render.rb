require_relative "../document/xml_document"

module Metanorma
  class Compile
    # Formats whose output does not consult the fontist manifest.
    # HTML is font-free: the font manifest is only passed to mn2pdf
    # (compile_options.rb#font_manifest_mn2pdf), and HTML styling uses
    # the stylesheet's font names. Installing fonts for an HTML-only
    # compile is wasted work (and, where fontist cannot fetch the
    # formulas, a network stall of tens of seconds per document).
    NO_FONTIST_FORMATS = %i[xml presentation rxl mko json html].freeze

    # Native extensions whose engine keeps thread-local state (kaleidl
    # through parsanol, semalume). A DLL's static TLS is initialised
    # only for the thread that loads it and for threads created after
    # that on Windows: a lazy require from an output leg running on a
    # pool thread leaves the other pool threads without a TLS block,
    # and their first thread-local read aborts the process with a Rust
    # panic (metanorma-pdfa#199). They are loaded here, on the calling
    # thread, before the pool's threads exist.
    NATIVE_OUTPUT_LIBRARIES = %w[kaleidl semalume].freeze

    def preload_native_output_libraries
      NATIVE_OUTPUT_LIBRARIES.each { |lib| require lib }
    end

    # Generate presentation XML from the semantic document
    def generate_presentation_xml(source_file, semantic, bibdata, output_paths,
                                  opt)
      process_ext(:presentation, source_file, semantic, bibdata, output_paths,
                  opt)
    end

    # Generate multiple output formats with parallel processing
    def generate_outputs_parallel(
      source_file, semantic, bibdata, extensions, output_paths, options
    )
      preload_native_output_libraries
      @queue = ::Metanorma::Util::WorkersPool.new(
        ENV["METANORMA_PARALLEL"]&.to_i || DEFAULT_NUM_WORKERS,
      )
      # Install required fonts for all extensions
      @timer.time("font install") do
        gather_and_install_fonts(source_file, options.dup, extensions)
      end
      # Process each extension in order
      process_extensions_in_order(
        source_file, semantic, bibdata, extensions, output_paths, options
      )
      @queue.shutdown
    end

    def process_extensions_in_order(
      source_file, semantic, bibdata, extensions, output_paths, options
    )
      Util.sort_extensions_execution(extensions).each do |ext|
        process_ext(
          ext, source_file, semantic, bibdata, output_paths, options
        ) or break
      end
    end

    # Export given bibliographic data to Relaton XML on disk
    # @param bibdata [Nokogiri::XML::Element] the bibliographic data element
    # @param options [Hash] compilation options
    def export_relaton_from_bibdata(bibdata, options)
      options[:relaton] or return
      export_output(options[:relaton], bibdata.to_xml)
    end

    # @param xml [Nokogiri::XML::Document] the XML document
    # @return [Nokogiri::XML::Element] the bibliographic data element
    def extract_relaton_metadata(xml)
      xml.at("//bibdata") || xml.at("//xmlns:bibdata")
    end

    # Re-root a bibdata Node into a document of its own. The returned
    # node answers the same metadata reads downstream (filename
    # templates, relaton export), but no longer pins the full-document
    # DOM it was parsed from — for large documents that DOM is the
    # bulk of the compile's retained memory through the output phase.
    def reroot_bibdata(bibdata)
      return bibdata unless bibdata.is_a?(Moxml::Node)

      doc = Moxml.parse(bibdata.to_xml)
      doc.at("//bibdata") || doc.at("//xmlns:bibdata") ||
        doc.root || bibdata
    end

    def wrap_html(options, file_extension, outfilename)
      if options[:wrapper] && /html$/.match(file_extension)
        outfilename = outfilename.sub(/\.html$/, "")
        FileUtils.mkdir_p outfilename
        FileUtils.mv "#{outfilename}.html", outfilename
        FileUtils.mv "#{outfilename}_images", outfilename, force: true
      end
    end

    # isodoc is Raw Metanorma XML
    def gather_and_install_fonts(source_file, options, extensions)
      return if (extensions - NO_FONTIST_FORMATS).empty?

      install_options = @processor.extract_options(source_file).merge(options)
      font_install(install_options)
    end

    # Process a single extension (output format)
    def process_ext(ext, source_file, semantic, bibdata, output_paths,
                    options)
      output_paths[:ext] = effective_output_formats(options)[ext]
      output_paths[:out] = @output_filename.for_format(ext) ||
        output_paths[:xml].sub(/\.[^.]+$/, ".#{output_paths[:ext]}")
      isodoc_options = get_isodoc_options(source_file, options, ext)
      if ext == :presentation && Array(@extensions).include?(:html)
        isodoc_options[:store_presentation_document] = true
      end

      # Handle special cases first
      return true if special_ext?(ext, options) && @timer.time(ext) do
        process_ext_special(
          ext, semantic, bibdata, output_paths, options, isodoc_options
        )
      end

      # Semantic XML does not feed the plan-lane presentation DOM; when
      # another output leg needs presentation XML, serialize the semantic
      # XML on the worker pool concurrently with the presentation/HTML
      # transform.
      if ext == :xml && @queue && semantic.respond_to?(:direct_dom_lane?) &&
          semantic.direct_dom_lane? &&
          @extensions.any? { |e| uses_presentation_xml?(e, options) }
        semantic.mark_xml_consumer! if semantic.respond_to?(:mark_xml_consumer!)
        @queue.schedule(ext, semantic, output_paths.dup, isodoc_options.dup,
                        options.dup) do |a, sem, paths, iso, opts|
          @timer.time(a) do
            process_from_semantic_xml(a, paths, sem, iso, opts)
          end
        end
        return true
      end

      # Otherwise, determine if it uses presentation XML
      if uses_presentation_xml?(ext, options)
        # Format requires presentation XML first, then convert to final format
        process_via_presentation_xml(ext, output_paths, options, isodoc_options)
      else
        # Format can be generated directly from semantic XML
        @timer.time(ext) do
          process_from_semantic_xml(
            ext, output_paths, semantic, isodoc_options, options
          )
        end
      end
    end

    # Once the presentation leg has consumed the DOM, release the semantic
    # model unless a later output still needs to materialise semantic XML.
    def release_semantic_model_after(ext, semantic, options)
      return unless ext == :presentation
      return unless semantic.respond_to?(:release_model!)
      return if later_semantic_xml_consumer?(options, semantic)

      semantic.release_model!
    end

    def later_semantic_xml_consumer?(options, semantic)
      return true if semantic.respond_to?(:xml_consumer_pending?) &&
        semantic.xml_consumer_pending?
      return false if semantic.respond_to?(:to_xml_materialized?) &&
        semantic.to_xml_materialized?

      ordered = Util.sort_extensions_execution(Array(@extensions))
      index = ordered.index(:presentation)
      remaining = index ? ordered[(index + 1)..] : []
      remaining.any? do |ext|
        (ext == :html && options[:sectionsplit]) ||
          (!uses_presentation_xml?(ext, options) && ext != :presentation)
      end
    end

    # Whether process_ext_special handles ext itself
    def special_ext?(ext, options)
      %i(rxl mko json).include?(ext) ||
        (ext == :presentation && options[:passthrough_presentation_xml]) ||
        (ext == :html && options[:sectionsplit])
    end

    # Process special extensions with custom handling
    def process_ext_special(
      ext, semantic, bibdata, output_paths, options, isodoc_options
    )
      if ext == :rxl
        # Special case: Relaton export
        export_relaton_from_bibdata(
          bibdata,
          options.merge(relaton: output_paths[:out]),
        )
        true
      elsif ext == :presentation && options[:passthrough_presentation_xml]
        # Special case: Pass through presentation XML
        f = if File.exist?(output_paths[:orig_filename])
              output_paths[:orig_filename]
            else
              output_paths[:xml]
            end
        FileUtils.cp f, output_paths[:presentationxml]
        true
      elsif ext == :mko
        # Harness format: export the MKO bundle from the typed model
        export_mko_bundle(output_paths)
        true
      elsif ext == :json
        # Harness format: Metanorma JSON, the serialized document model
        export_json(semantic_xml(semantic), output_paths)
        true
      elsif ext == :html && options[:sectionsplit]
        # Special case: Split HTML into sections
        sectionsplit_convert(
          output_paths[:xml], semantic_xml(semantic), output_paths[:out],
          isodoc_options
        )
        true
      else
        false
      end
    end

    # Export the MKO machine serialization (metanorma-mko). The
    # semantic and presentation XML are already on disk by the time this
    # runs; Mko resolves the flavor model via the Core::Flavors registry.
    def export_mko_bundle(output_paths)
      require_relative "../mko"
      # model side: the projection walk + export entry points
      require_relative "../mko/model"
      # :xml is the freshly written semantic XML; orig_filename is the
      # adoc SOURCE and is only right when an output_dir kept the
      # semantic XML at the input location.
      semantic_path = semantic_xml_path(output_paths)
      presentation = if File.exist?(output_paths[:presentationxml])
                       File.read(output_paths[:presentationxml])
                     end
      Metanorma::Mko.export(File.read(semantic_path),
                            to: File.dirname(output_paths[:out]),
                            presentation_xml: presentation)
    rescue LoadError => e
      @log.add_msg(MKO_OUTPUT: { category: "MKO Output",
                                 error: "the mko output format requires " \
                                        "the metanorma-mko gem: %s",
                                 severity: 0 })
      @log.add("MKO_OUTPUT", nil, params: [e.message])
      nil
    end

    # Export Metanorma JSON: the semantic XML parsed into the flavor's
    # metanorma-document model and serialized through the Mirror model
    # (metanorma-mirror, a dependency of metanorma-document), never a
    # hand-built hash. The flavor comes from the processor. The semantic
    # XML is not necessarily on disk (only when :xml is requested), so it
    # is taken from memory.
    def export_json(sem_xml, output_paths)
      # A JSON left by an earlier run would misrepresent this input if
      # serialization fails below.
      FileUtils.rm_f(output_paths[:out])
      require "tempfile"
      require_relative "../document"
      require_relative "../mirror"
      Tempfile.create(%w(mn-json .xml)) do |f|
        f.write(sem_xml.to_s)
        f.close
        # A processor's short is a symbol, or a list of aliases whose last
        # entry is the flavor gem's name (cc: %i[csd cc]).
        flavor = Array(@processor.short).last.to_s
        guide = Metanorma::Mirror::Output::Pipeline
          .new(xml_path: f.path, flavor: flavor).process
        # Mirror yields no content for a model it cannot transform: say so
        # rather than write a "null" document.
        guide.content or
          return json_output_error("metanorma-mirror cannot serialize the " \
                                   "%s document model", flavor)
        # The parser already bounds the input depth, so JSON's default
        # nesting limit of 100 only rejects documents the model can hold.
        File.write(output_paths[:out],
                   JSON.pretty_generate(guide.content.to_hash,
                                        max_nesting: false))
      end
    rescue LoadError => e
      json_output_error("the json output format requires the " \
                        "metanorma-document gem: %s", e.message)
    rescue StandardError, SystemStackError => e
      # Mirror (ArgumentError) or the write (Errno::EACCES) failed: record
      # the artifact as failed rather than raise with an empty @errors.
      # SystemStackError is not a StandardError: the XML adapter can
      # exhaust the stack on a deeply nested document.
      FileUtils.rm_f(output_paths[:out])
      json_output_error("the json output failed: %s",
                        "#{e.class}: #{e.message}")
    end

    # No JSON was written, so the failure joins @errors like any missing
    # artifact (#601) and the CLI exits non-zero.
    def json_output_error(message, param)
      @errors << format(message, param)
      @log.add_msg(JSON_OUTPUT: { category: "JSON Output", error: message,
                                  severity: 0 })
      @log.add("JSON_OUTPUT", nil, params: [param])
      nil
    end

    # :xml is the freshly written semantic XML; orig_filename is the
    # adoc SOURCE and is only right when an output_dir kept the
    # semantic XML at the input location.
    def semantic_xml_path(output_paths)
      [output_paths[:xml], output_paths[:orig_filename]]
        .find { |p1| p1 && File.exist?(p1) && File.extname(p1) != ".adoc" }
    end

    # Process format that requires presentation XML
    def process_via_presentation_xml(ext, output_paths, options, isodoc_options)
      @queue.schedule(ext, output_paths.dup, options.dup,
                      isodoc_options.dup) do |a, b, c, d|
                        @timer.time(a) do
                          process_output_from_presentation_xml(a, b, c, d)
                        end
                      end
    end

    # Generate output format from presentation XML
    def process_output_from_presentation_xml(ext, output_paths, options,
                                             isodoc_options)
      @processor.output(nil, output_paths[:presentationxml],
                        output_paths[:out], ext, isodoc_options)
      wrap_html(options, output_paths[:ext], output_paths[:out])
      # Each extension converter leaves a full DOM of the presentation XML
      # behind; collect it before the next extension stacks its own. After
      # the final extension there is nothing left to protect.
      GC.start if Ractor.current == Ractor.main && !last_output_ext?(ext)
    rescue StandardError => e
      output_error(e, options)
    end

    # Process format directly from semantic XML. A converter error is
    # handled by output_error.
    def process_from_semantic_xml(ext, output_paths, semantic, isodoc_options,
                                  options = {})
      input = if ext == :presentation && semantic.respond_to?(:document)
                semantic.document.tap do
                  release_semantic_model_after(ext, semantic, options)
                end
              else
                semantic_xml(semantic)
              end
      @processor.output(input, output_paths[:xml], output_paths[:out],
                        ext, isodoc_options)
      release_presentation_dom(input, ext, isodoc_options)
      GC.start if Ractor.current == Ractor.main && !last_output_ext?(ext)
      true # Return as Thread equivalent
    rescue StandardError => e
      output_error(e, options)
      ext != :presentation
    end

    # assume we pass in Presentation XML, but we want to recover Semantic XML
    def sectionsplit_convert(input_filename, file, output_filename = nil,
                             opts = {})
      # A converter per split, on this compile's work root: its scratch
      # is torn down with the root, and no root outlives its document
      isodoc = Metanorma::Presentation::XMLConvert.new(workdir: @work_root)
      input_filename += ".xml" unless input_filename.match?(/\.xml$/)
      File.exist?(input_filename) or export_output(input_filename, file)
      presxml = File.read(input_filename, encoding: "utf-8")
      _xml, filename, dir = isodoc.convert_init(presxml, input_filename, false)
      ::Metanorma::Collection::Sectionsplit.new(
        input: input_filename, isodoc: isodoc, xml: presxml,
        base: File.basename(output_filename || filename),
        sectionsplit_filename: opts[:sectionsplit_filename],
        output: output_filename || filename, dir: dir, compile_opts: opts
      ).build_collection
    end

    # The semantic XML string, materialising a lazy semantic document only
    # when an output format actually needs the text.
    def semantic_xml(semantic)
      semantic.respond_to?(:to_xml) ? semantic.to_xml : semantic
    end

    # When no later leg consumes the transformed presentation DOM (no
    # in-memory handoff to HTML, or passthrough output), release the
    # adapter caches that would otherwise pin it in Moxml's strong
    # attachment registry.
    def release_presentation_dom(input, ext, isodoc_options)
      return unless ext == :presentation
      return if isodoc_options[:store_presentation_document]
      return unless input.respond_to?(:native) &&
        defined?(Metanorma::Document::XMLDocument)

      Metanorma::Document::XMLDocument.release(input)
    end

    private

    # Whether +ext+ is the final output extension of this compile. A full
    # GC after the last converter only walks the heap the process is about
    # to discard (or that the caller will collect naturally); keep it for
    # every extension that has another output converter following it, where
    # the previous converter's DOMs would otherwise stack on the next one.
    def last_output_ext?(ext)
      ordered = Util.sort_extensions_execution(Array(@extensions))
      ordered.last == ext
    end

    # An output converter error (any format) becomes an error-policy
    # :presentation Diagnostic the gate fails the build on, as in
    # stage_guard. Its artifact is missing, so the class+message line is
    # still pooled into @errors (#601, #586), but no backtrace is
    # printed: it is in the Diagnostic's context. When the gate would not
    # fail on it (novalid, suppression), isodoc_error_process reports it
    # as before.
    def output_error(err, options)
      stage_failed?(err, :presentation, options) or
        return isodoc_error_process(err)
      @errors << "#{err.class}: #{err.message}"
    end

    # An output stage that raises has not produced its artifact, so the
    # failure must reach the caller however Compile is consumed: the
    # message is pooled into @errors unconditionally (#601) — the
    # standalone CLI reports the pool and aborts, so a missing artifact
    # can never pair with exit code 0; the collection renderer
    # attributes it to the failed member (#586). The class+message line
    # is also printed here in all cases, so it sits adjacent to its
    # backtrace in the build log: a pooled message surfaces only at end
    # of run, and a bare backtrace mid-log is undiagnosable. The
    # exception class is retained because for errors like
    # Encoding::UndefinedConversionError it carries half the diagnosis.
    def isodoc_error_process(err)
      msg = "#{err.class}: #{err.message}"
      @errors << msg
      @on_error == :return and return
      puts msg
      puts err.backtrace.join("\n")
    end
  end
end
