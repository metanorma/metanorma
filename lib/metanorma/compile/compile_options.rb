require "csv"
require "moxml"

module Metanorma
  class Compile
    module CompileOptions
      def require_libraries(options)
        options&.dig(:require)&.each { |r| require r }
      end

      OUTPUT_EXTENSIONS_XPATH =
        "/*/*[local-name()='metanorma-extension']/" \
        "*[local-name()='presentation-metadata']/" \
        "*[local-name()='output-extensions']".freeze

      def extract_xml_options(file)
        xml = Moxml.parse(file, strict: false)
        xml.root or return {}
        # Keys are set only when present: options_in_file merges this hash
        # over the AsciiDoc header options, and an absent key must not
        # clear them.
        { type: xml_root_type(xml), extensions: xml_output_extensions(xml) }
          .compact
      end

      def xml_root_type(xml)
        @registry.root_tags.find { |_, v| v == xml.root.name }&.first
      end

      def xml_output_extensions(xml)
        ext = xml.at(OUTPUT_EXTENSIONS_XPATH)&.text&.strip
        ext unless ext.nil? || ext.empty?
      end

      def extract_options(filename, options)
        o = options_in_file(filename)
        extract_flavor_options(options, o)
        extract_dir_options(options, o, filename)
        extract_extension_options(options, o)
        format = source_format(filename)
        options[:format] ||= format
        # The metanorma CLI passes its default `-f asciidoc` even for a .sel
        # source, so a .sel extension selects the Selagraph format over that
        # default; an explicit non-default format is preserved.
        if format == :selagraph && options[:format].to_s == "asciidoc"
          options[:format] = :selagraph
        end
        options[:filename] = filename
        options[:fontlicenseagreement] ||= "no-install-fonts"
        options[:novalid] = o[:novalid] if o[:novalid]
        options
      end

      def extract_extension_options(opt, doc_opt)
        opt[:extension_keys] == [:all] and opt[:extension_keys] = []
        ext = opt[:extension_keys] || []
        doc_opt[:extensions] == "all" and doc_opt[:extensions] = ""
        ext1 = (doc_opt[:extensions] || "").split(/, */).map(&:to_sym)
        !ext1.empty? && ext.empty? and opt[:extension_keys] = ext1
        opt[:extension_keys]&.empty? and opt[:extension_keys] = nil
      end

      def source_format(filename)
        filename = filename.path if filename.is_a?(Tempfile)
        case File.extname(filename.to_s).downcase
        when ".sel" then :selagraph
        else :asciidoc
        end
      end

      def options_in_file(filename)
        # the adoc preprocessing path re-extracts options from a Tempfile
        filename = filename.path if filename.is_a?(Tempfile)
        content = read_file(filename)
        # XML inputs carry no AsciiDoc header options; booting the adoc
        # pipeline for them only drags every plugin into the compile.
        return extract_xml_options(content) if filename.end_with?(".xml")
        return extract_selagraph_options(content) if filename.end_with?(".sel")

        Metanorma::Input::Header.extract_metanorma_options(content)
          .merge(extract_xml_options(content))
      end

      # Selagraph's document attributes and metadata block carry the same
      # compile options an AsciiDoc header does; read them off the parsed
      # CoreModel instead of running the AsciiDoc header splitter.
      def extract_selagraph_options(content)
        require "ceradoc"
        core = ::Ceradoc.parse(content, format: :selagraph)
        attrs = Array(core.attributes&.entries).to_h do |entry|
          [entry.key.to_s, entry.value.to_s]
        end
        meta = lambda do |name|
          values = [attrs[name], attrs["meta.#{name}"]]
          values.find { |value| !value.nil? && !value.empty? }
        end
        type = meta.call("mn-document-class") || meta.call("document-class") ||
          meta.call("mn-flavor") || meta.call("flavor")
        type ||= selagraph_module_flavor(core)
        extensions = meta.call("mn-output-extensions") ||
          meta.call("output-extensions")
        relaton = meta.call("mn-relaton-output-file") ||
          meta.call("relaton-output-file")
        keep_asciimath = meta.call("mn-keep-asciimath") ||
          meta.call("keep-asciimath")
        asciimath = if keep_asciimath.nil? || keep_asciimath == "false"
                      nil
                    else
                      true
                    end
        novalid = !attrs["novalid"].nil? || nil
        {
          type: type&.strip,
          extensions: extensions&.strip,
          relaton: relaton&.strip,
          asciimath: asciimath,
          novalid: novalid,
        }.compact
      end

      SELAGRAPH_FLAVOR_MODULES = {
        "iso-standard" => "iso",
        "iso" => "iso",
        "iho" => "iho",
        "bipm" => "bipm",
        "pdfa" => "pdfa",
        "generic" => "generic",
      }.freeze

      def selagraph_module_flavor(core)
        Array(core.element_attributes).each do |attribute|
          next unless attribute.name.to_s == "use"

          name = attribute.value.to_s.strip.delete_prefix("metanorma-")
          flavor = SELAGRAPH_FLAVOR_MODULES[name]
          return flavor if flavor
        end
        nil
      end

      def extract_flavor_options(options, options_in_file)
        options[:type] ||= options_in_file[:type]
        options[:type] = options[:type]&.to_sym
        options[:supplied_type] = options[:type]
        t = @registry.alias(options[:type]) and options[:type] = t
      end

      def extract_dir_options(options, options_in_file, filename)
        filename.is_a?(Tempfile) and return
        dir = filename.sub(%r(/[^/]+$), "/")
        options_in_file[:relaton] and
          options[:relaton] ||= File.join(dir,
                                          options_in_file[:relaton])
        options_in_file[:sourcecode] and
          options[:sourcecode] ||= File.join(dir,
                                             options_in_file[:sourcecode])
      end

      # Document-model transformer specs contributed by the active taste
      # (+options[:supplied_type]+), or +{}+. Lets a taste (e.g. OIML) make its
      # own output format selectable and choose its presentation/semantic leg,
      # via the taste-aware metanorma-core Processor (metanorma-core#12).
      def taste_transformers(options)
        taste = options[:supplied_type]
        return {} unless taste && defined?(Metanorma::TasteRegister) &&
          Metanorma::TasteRegister.respond_to?(:document_transformers_for)

        Metanorma::TasteRegister.document_transformers_for(taste) || {}
      end

      # Harness formats available to every flavor, regardless of the
      # processor's own list. MKO and JSON (metanorma-document) are
      # resolved via Core::Flavors, so they need nothing from the flavor
      # gems.
      HARNESS_OUTPUT_FORMATS = { mko: "mko", json: "json" }.freeze

      # Formats a flavor offers by default: its own list plus
      # taste-contributed document-model formats. The harness formats
      # (mko, json) are deliberately absent — they are opt-in via
      # --extensions, never a surprise default output.
      def default_output_formats(options)
        @processor.output_formats
                  .merge(
                    taste_transformers(options)
                      .transform_values { |spec| spec[:suffix] }.compact,
                  )
      end

      # The default formats merged with the harness formats, so those
      # pass extension validation and get an output suffix.
      def effective_output_formats(options)
        default_output_formats(options).merge(HARNESS_OUTPUT_FORMATS)
      end

      # Whether +ext+ is generated from presentation XML, honouring both the
      # processor's own answer and a taste transformer's +:presentation+ flag.
      def uses_presentation_xml?(ext, options)
        ext == :mko || # unit numbering comes from the presentation model
          @processor.use_presentation_xml(ext) ||
          (taste_transformers(options)[ext] || {})[:presentation] == true
      end

      def get_extensions(options)
        @output_formats = effective_output_formats(options)
        ext = extract_extensions(options)
        !ext.include?(:presentation) && ext.any? do |e|
          uses_presentation_xml?(e, options)
        end and ext << :presentation
        !ext.include?(:rxl) && options[:site_generate] and
          ext << :rxl
        # Keep options[:extension_keys] in sync: get_isodoc_options filters
        # output_formats by extension_keys, and presentation is an implicit
        # dependency of html/doc/pdf — if it is only on the local +ext+ array,
        # the filter strips it from the formats table (and, when the processor
        # hands out a live hash, permanently from the flavor config).
        options[:extension_keys] = ext
        ext
      end

      def extract_extensions(options)
        formats = @output_formats ||= effective_output_formats(options)
        options[:extension_keys] ||=
          default_output_formats(options).reduce([]) { |memo, (k, _)| memo << k }
        one_word_format(supported_extensions(options, formats), formats)
      end

      def supported_extensions(options, formats)
        options[:extension_keys].reduce([]) do |memo, e|
          if formats[e] then memo << e
          else
            unsupported_format_error(e)
            memo
          end
        end
      end

      # Where :doc and :docx name one file, write it once.
      def one_word_format(extensions, formats)
        return extensions unless extensions.include?(:doc) &&
          formats[:doc] == formats[:docx]

        extensions - [:docx]
      end

      def font_install(opt)
        @fontist_installed or
          Util::FontistHelper.install_fonts(@processor, opt)
        @fontist_installed = true
      end

      private

      def unsupported_format_error(ext)
        message = "[metanorma] Error: #{ext} format is not supported " \
          "for this standard."
        @errors << message
        Util.log(message, :error)
      end

      def get_isodoc_options(file, options, ext)
        # An XML input carries no AsciiDoc header: the header options read
        # from the document's source stand in for the ones the processor
        # would have extracted from it.
        ret = options[:header_options].to_h
          .merge(@processor.extract_options(file))
        get_isodoc_fileparams(options, ret)
        copy_isodoc_options_attrs(options, ret)
        font_manifest_mn2pdf(options, ret, ext)
        # Filter a COPY — never select! the processor's live formats table.
        # Generic (and any flavor that returns configuration.formats directly)
        # would otherwise permanently lose :presentation after the first
        # html/doc request that did not list presentation in extension_keys.
        if ret[:output_formats]
          keys = options[:extension_keys] || []
          ret[:output_formats] = ret[:output_formats]
            .select { |k, _| keys.include?(k) }
        end
        ret[:log] = @log
        ret
      end

      def get_isodoc_fileparams(options, ret)
        %i(i18nyaml relatonrenderconfig).each do |k|
          dir = File.dirname(options[:filename])
          ret[k] or next
          (Pathname.new ret[k]).absolute? or
            ret[k] = File.join(dir, ret[k])
        end
      end

      def copy_isodoc_options_attrs(options, ret)
        ret[:datauriimage] = true if options[:datauriimage]
        ret[:sourcefilename] = options[:filename]
        # Every output format leg of the compile shares the one work root
        # (asset store + scratch) created by init_work_root (isodoc#920).
        ret[:workdir] = options[:workdir]
        # Carry the active taste through to Processor#output, so its taste-aware
        # document_transformers resolve there (metanorma-core#12).
        ret[:supplied_type] = options[:supplied_type]
        %i(bare sectionsplit sectionsplit_filename install_fonts baseassetpath
           aligncrosselements tocfigures toctables tocrecommendations tocexamples
           strict fonts)
          .each { |x| ret[x] ||= options[x] }
      end

      def font_manifest_mn2pdf(options, ret, ext)
        custom_fonts = Util::FontistHelper
          .has_custom_fonts?(@processor, options, ret)

        ext == :pdf && custom_fonts and
          ret[:mn2pdf] = {
            font_manifest: Util::FontistHelper.location_manifest(
              @processor, ret,
              continue_without_fonts: options[:continue_without_fonts],
            ),
          }
      end
    end
  end
end
