require_relative "common"
require_relative "asset_store"
require "digest"
require "fileutils"
require "tempfile"
require "tmpdir"
require_relative "../i18n"
require_relative "../document/xml_document"
require_relative "presentation_function/utils"
require_relative "html_snippet"
require_relative "init"
require_relative "../../mn-requirements"

module Metanorma
  module Presentation
  class Convert < ::Metanorma::Presentation::Common
    include PresentationFunction::Utils
    include HtmlSnippet

    attr_accessor :options, :i18n, :meta, :xrefs, :reqt_models,
                  :requirements_processor, :doctype, :bibrender,
                  :tempfile_cache, :wordcoverpage, :wordintropage, :localdir

    # htmlstylesheet: Generic stylesheet for HTML
    # htmlstylesheet_override: Override stylesheet for HTML
    # wordstylesheet: Generic stylesheet for Word
    # wordstylesheet_override: Override stylesheet for Word
    # standardsheet: Stylesheet specific to Standard
    # header: Header file for Word
    # htmlcoverpage: Cover page for HTML
    # wordcoverpage: Cover page for Word
    # htmlintropage: Introductory page for HTML
    # wordintropage: Introductory page for Word
    # normalfontsize: Font size for body text
    # smallerfontsize: Font size for smaller than body text
    # monospacefontsize: Font size for monospace font
    # footnotefontsize: Font size for footnotes
    # i18nyaml: YAML file for internationalisation of text
    # ulstyle: list style in Word CSS for unordered lists
    # olstyle: list style in Word CSS for ordered lists
    # bodyfont: font to use for body text
    # headerfont: font to use for header text
    # monospace: font to use for monospace text
    # suppressheadingnumbers: suppress heading numbers for clauses
    # scripts: Scripts file for HTML
    # scripts_override: Override scripts file for HTML
    # scripts_pdf: Scripts file for PDF (not used in XSLT PDF)
    # datauriimage: Encode images in HTML output as data URIs
    # breakupurlsintables: whether to insert spaces in URLs in tables
    #   every 40-odd chars
    # sectionsplit: split up HTML output on sections
    # bare: do not insert any prefatory material (coverpage, boilerplate)
    # tocfigures: add ToC for figures
    # toctables: add ToC for tables
    # tocrecommendations: add ToC for recommendations
    # tocexamples: add ToC for examples
    # fonts: fontist fonts to install
    # fontlicenseagreement: fontist font license agreement
    # modspecidentifierbase: base prefix for any Modspec identifiers
    # sourcehighlighter: whether to apply sourcecode highlighting
    # semantic_xml_insert: whether to insert into presentation XML
    #   a copy of semantic XML
    # workdir: work root for this compile, hosting the shared asset store
    #   and per-converter scratch directories. Supplied by the compile
    #   driver (Metanorma::Compile), which owns its lifecycle; when absent,
    #   each standalone converter uses its own isolated root.
    # output_formats: hash of supported output formats and suffixes
    def initialize(options) # rubocop:disable Lint/MissingSuper
      @options = options_preprocess(options)
      init_stylesheets(@options)
      init_covers(@options)
      init_toc(@options)
      init_fonts(@options)
      init_processing
      init_locations(@options)
      init_i18n(@options)
      init_rendering(@options)
      init_arrangement(@options)
    end

    def requirements_processor
      Metanorma::Requirements
    end

    def bibrenderer(options = {})
      ::Relaton::Render::IsoDoc::General
        .new(options.merge(language: @lang, script: @script,
                           i18nhash: @i18n.get, config: @relatonrenderconfig))
    end

    def convert_init(file, input_filename, debug)
      docxml = parse_document_input(file)
      @openmathdelim, @closemathdelim = if file.is_a?(String)
                                         extract_delims(file)
                                       else
                                         extract_delims_from(docxml)
                                       end
      filename, dir = init_file(input_filename, file, debug)
      docxml_var_init(docxml)
      convert_i18n_init(docxml)
      metadata_init(@lang, @script, @locale, @i18n)
      convert_xref_init
      [docxml, filename, dir]
    end

    # The presentation input is either XML text (the legacy path) or an
    # already parsed DOM/document handed down by the compile driver, so
    # the semantic stage's native document is transformed in place
    # instead of being serialized, re-read and re-parsed.
    def parse_document_input(file)
      return Moxml.parse(file, strict: false) if file.is_a?(String)
      return file if file.respond_to?(:root) && file.respond_to?(:xpath)
      if defined?(::Leptris::XML::Document) &&
          file.is_a?(::Leptris::XML::Document)
        return Metanorma::Document::XMLDocument.wrap(file)
      end

      Moxml.parse(file.to_s, strict: false)
    end

    # Delimiter collision detection needs the document's text; a native
    # DOM exposes it without serializing the whole tree.
    def extract_delims_from(docxml)
      native = docxml.respond_to?(:native) ? docxml.native : docxml
      text = if native.respond_to?(:root) &&
          native.root.respond_to?(:inner_text)
               native.root.inner_text.to_s
             elsif docxml.respond_to?(:to_xml)
               docxml.to_xml
             else
               docxml.to_s
             end
      extract_delims(text)
    end

    def convert_xref_init
      xref_init(@lang, @script, self, @i18n,
                { locale: @locale, bibrender: @bibrender })
      @xrefs.reqt_models = @reqt_models
      @xrefs.klass.doctype = @doctype
    end

    def convert_i18n_init(docxml)
      convert_i18n_init1(docxml)
      i18n_init(@lang, @script, @locale)
      @bibrender ||= bibrenderer
      @reqt_models = requirements_processor
        .new({ conv: presentation_xml_converter, default: "default",
               lang: @lang, script: @script,
               locale: @locale, labels: @i18n.get,
               modspecidentifierbase: @modspecidentifierbase })
    end

    def convert_i18n_init1(docxml)
      lang = docxml.at(ns("//bibdata/language")) and @lang = lang.text
      if script = docxml.at(ns("//bibdata/script"))
        @script = script.text
      elsif lang
        @script = ::Metanorma::Utils::default_script(@lang)
      end
      locale = docxml.at(ns("//bibdata/locale")) and @locale = locale.text
    end

    def convert(input_filename, file = nil, debug = false,
                output_filename = nil)
      file = File.read(input_filename, encoding: "utf-8") if file.nil?
      docxml, filename, dir = convert_init(file, input_filename, debug)
      result = convert1(docxml, filename, dir)
      output_filename ||= "#{filename}.#{@suffix}"
      document_converted(docxml, output_filename)
      debug and return result
      postprocess(result, output_filename, dir)
    ensure
      # The compile driver owns the work root when it supplies one; a
      # root this converter derived for itself is removed with the
      # conversion. Debug runs keep everything for inspection.
      teardown_workdir unless debug
    end

    # Hook for converters that keep the converted DOM in memory for a
    # later leg of the same compile. No-op by default.
    def document_converted(_docxml, _output_filename); end

    # Remove the work root if and only if this converter created it, and
    # release the persisted tempfiles collected during conversion (e.g.
    # data-URI images and the XML handed to mn2pdf).
    def teardown_workdir
      Array(@tempfile_cache).each do |file|
        file&.close!
      rescue StandardError
        nil
      end
      @tempfile_cache = []
      @workdir && @workdir_owner and FileUtils.rm_rf(@workdir)
    end

    def middle_clause(_docxml = nil)
      "//clause[parent::sections][not(@type = 'scope')]" \
        "[not(descendant::terms)][not(descendant::references)]"
    end

    def target_pdf(node)
      if node["target"].include?("#") then node["target"].sub("#", ".pdf#")
      else "##{node['target']}"
      end
    end

    # use a different class than self for rendering, as a result
    # of document-specific criteria
    # but pass on any singleton methods defined on top of the self instance
    def swap_renderer(oldklass, newklass, file, input_filename, debug)
      ref = oldklass # avoid oldklass == self for indirection of methods
      oldklass.singleton_methods.each do |x|
        newklass.define_singleton_method(x) do |*args|
          ref.public_send(x, *args)
        end
      end
      oldklass.singleton_methods.empty? or
        newklass.convert_init(file, input_filename, debug)
    end
  end
end
end
