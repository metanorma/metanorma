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

      # XML options come from a document root or the output-extensions
      # element; AsciiDoc source carries neither, so it is not handed to
      # the XML parser at all.
      XML_OPTION_CONTENT = /\A(?:\uFEFF|\s)*<|<output-extensions/

      def extract_xml_options(file)
        return {} unless file.to_s.match?(XML_OPTION_CONTENT)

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
        extracted = options_in_file(filename)
        apply_options(extracted, options, filename: filename)
      end

      # Options extracted directly from processed source +content+ (no
      # Tempfile round-trip). +header+ is the already-parsed AsciiDoc
      # header, when the caller has it; the directory of the input file
      # was applied when its options were first extracted, so relative
      # paths are not resolved again here.
      def extract_options_from_content(content, options, header: nil)
        o = options_in_content(content, header: header)
        extract_flavor_options(options, o)
        extract_extension_options(options, o)
        options[:format] ||= :asciidoc
        options[:fontlicenseagreement] ||= "no-install-fonts"
        options[:novalid] = o[:novalid] if o[:novalid]
        options
      end

      def apply_options(extracted, options, filename:)
        extract_flavor_options(options, extracted)
        extract_dir_options(options, extracted, filename)
        extract_extension_options(options, extracted)
        options[:format] ||= :asciidoc
        options[:filename] = filename
        options[:fontlicenseagreement] ||= "no-install-fonts"
        options[:novalid] = extracted[:novalid] if extracted[:novalid]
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

      def options_in_file(filename)
        # the adoc preprocessing path re-extracts options from a Tempfile
        filename = filename.path if filename.is_a?(Tempfile)
        content = read_file(filename)
        # XML inputs carry no AsciiDoc header options; booting the adoc
        # pipeline for them only drags every plugin into the compile.
        return extract_xml_options(content) if filename.end_with?(".xml")

        options_in_content(content)
      end

      # Options declared in +content+: the metanorma attributes of its
      # AsciiDoc header plus any XML-declared options. +header+ is the
      # already-parsed header of +content+, when the caller has it.
      def options_in_content(content, header: nil)
        adoc = Metanorma::Input::Asciidoc.new
        hdr = header || adoc.header(content).first
        adoc.extract_metanorma_options(content, hdr)
          .merge(extract_xml_options(content))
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
      # (+options[:supplied_type]+), or +{}+. Lets a taste (e.g. OIML-CS)
      # make its own output format selectable and choose its
      # presentation/semantic leg, via the taste-aware metanorma-core
      # Processor (metanorma-core#12).
      def taste_transformers(options)
        taste = options[:supplied_type]
        return {} unless taste && defined?(Metanorma::TasteRegister) &&
          Metanorma::TasteRegister.respond_to?(:document_transformers_for)

        Metanorma::TasteRegister.document_transformers_for(taste) || {}
      end

      # Document-model transformer specs declared by the active flavor's
      # processor, merged with the active taste's. The processor's own
      # specs let a direct flavor (e.g. OIML) offer its output format
      # without a taste; a taste's specs layer on top.
      def document_transformers(options)
        processor_transformers.merge(taste_transformers(options))
      end

      def processor_transformers
        return {} unless @processor.respond_to?(:document_transformers)

        @processor.document_transformers || {}
      end

      # Harness formats available to every flavor, regardless of the
      # processor's own list. MKO and JSON (metanorma-document) are
      # resolved via Core::Flavors, so they need nothing from the flavor
      # gems.
      HARNESS_OUTPUT_FORMATS = { mko: "mko", json: "json" }.freeze

      # Formats a flavor offers by default: its own list plus document-model
      # formats declared by its processor and the active taste. The harness
      # formats (mko, json) are deliberately absent — they are opt-in via
      # --extensions, never a surprise default output.
      def default_output_formats(options)
        @processor.output_formats
                  .merge(
                    document_transformers(options)
                      .transform_values { |spec| spec[:suffix] }.compact,
                  )
      end

      # The default formats merged with the harness formats, so those
      # pass extension validation and get an output suffix.
      def effective_output_formats(options)
        default_output_formats(options).merge(HARNESS_OUTPUT_FORMATS)
      end

      # Whether +ext+ is generated from presentation XML, honouring both the
      # processor's own answer and a document-model transformer's
      # +:presentation+ flag.
      def uses_presentation_xml?(ext, options)
        ext == :mko || # unit numbering comes from the presentation model
          @processor.use_presentation_xml(ext) ||
          (document_transformers(options)[ext] || {})[:presentation] == true
      end

      def get_extensions(options)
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
        formats = effective_output_formats(options)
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

      # The processor's header attributes from +file+, extracted once
      # per compile: every output format shares the same source, so the
      # AsciiDoc header is not parsed per extension.
      def processor_extract_options(file)
        if @processor_options.nil? || !@processor_options_source.equal?(file)
          @processor_options_source = file
          @processor_options = @processor.extract_options(file)
        end
        @processor_options
      end

      def get_isodoc_options(file, options, ext)
        # An XML input carries no AsciiDoc header: the header options read
        # from the document's source stand in for the ones the processor
        # would have extracted from it.
        ret = options[:header_options].to_h
          .merge(processor_extract_options(file))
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
        %i(i18nyaml relatonrenderconfig htmlsitechrome).each do |k|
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
        # +novalid+ rides with the output options: the sectionsplit stage
        # compiles the split presentation XML with these options, and a
        # novalid compile must not gate there (metanorma#2048).
        %i(bare sectionsplit sectionsplit_filename install_fonts baseassetpath
           aligncrosselements tocfigures toctables tocrecommendations tocexamples
           strict fonts novalid)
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
