module Metanorma
  module Presentation
  class Convert < ::Metanorma::Presentation::Common
    def metadata_init(lang, script, locale, i18n)
      @meta = Metadata.new(lang, script, locale, i18n)
    end

    def xref_init(lang, script, _klass, i18n, options)
      @xrefs = Xref.new(lang, script, xref_host(@lang, @script), i18n,
                        options)
      @xrefs
    end

    # The object Xref asks for clause XPaths, connectives and the
    # bibliography renderer. Those all live on the base Convert (through the
    # Common mixins), so the host is a plain Convert, not an output-format
    # converter.
    def xref_host(lang, script)
      Convert.new(language: lang, script: script)
    end

    def i18n_init(lang, script, locale, i18nyaml = nil)
      payload = i18nyaml || @i18nyaml
      opts = { locale: locale, punctuation: @punctuation }.compact
      @i18n = if payload.is_a?(Hash)
                Metanorma::I18n.new(lang, script,
                                    **opts.merge(i18nhash: payload))
              else
                Metanorma::I18n.new(lang, script,
                                    **opts.merge(i18nyaml: payload))
              end
    end

    EMPTY_L10N_OPTIONS = {}.freeze
    private_constant :EMPTY_L10N_OPTIONS

    def l10n(expr, lang = @lang, script = @script, opt = nil)
      if opt.nil?
        if @locale
          @i18n.l10n(expr, lang, script, { locale: @locale })
        else
          @i18n.l10n(expr, lang, script, EMPTY_L10N_OPTIONS)
        end
      else
        opt[:locale] ||= @locale
        @i18n.l10n(expr, lang, script, opt)
      end
    end

    def presentation_xml_converter
      klass = if defined?(::Metanorma::Presentation::XMLConvert) &&
          is_a?(::Metanorma::Presentation::XMLConvert)
                self.class
              else
                ::Metanorma::Presentation::XMLConvert
              end
      klass.new(language: @lang, script: @script)
    end

    def docxml_var_init(xml)
      doctype_init(xml)
      toc_init(xml)
      @details_open = xml.at(ns("//metanorma-extension/presentation-metadata/" \
                                "html-details-open"))&.text != "false"
      @index_fold_case =
        xml.at(ns("//metanorma-extension/presentation-metadata/" \
                  "index-case-sensitive"))&.text != "true"
    end

    def doctype_init(docxml)
      @doctype = docxml.at(ns("//bibdata/ext/doctype"))&.text
      @subdoctype = docxml.at(ns("//bibdata/ext/subdoctype"))&.text
      @docscheme = docxml.at(ns("//metanorma-extension/presentation-metadata/" \
                                "document-scheme"))&.text
    end

    def toc_init(docxml)
      x = "//metanorma-extension/presentation-metadata/" \
          "toc-heading-levels"
      n = docxml.at(ns(x.sub("toc", "doc-toc"))) and
        @wordToClevels = n.text.to_i
      n = docxml.at(ns(x.sub("toc", "html-toc"))) and
        @htmlToClevels = n.text.to_i
    end

    def options_preprocess(options)
      options.merge!(default_fonts(options)) do |_, old, new|
        old || new
      end.merge!(default_file_locations(options)) do |_, old, new|
        old || new
      end
      options
    end

    def default_fonts(_options)
      {
        bodyfont: "Arial",
        headerfont: "Arial",
        monospacefont: "Courier New",
      }
    end

    # none for this parent gem, but will be populated in child gems
    # which have access to stylesheets &c
    def default_file_locations(_options)
      {}
    end

    def fonts_options
      {
        "bodyfont" => options[:bodyfont] || "Arial",
        "headerfont" => options[:headerfont] || "Arial",
        "monospacefont" => options[:monospacefont] || "Courier New",
        "normalfontsize" => options[:normalfontsize],
        "monospacefontsize" => options[:monospacefontsize],
        "smallerfontsize" => options[:smallerfontsize],
        "footnotefontsize" => options[:footnotefontsize],
      }
    end

    def init_rendering(options)
      @ulstyle = options[:ulstyle]
      @olstyle = options[:olstyle]
      @datauriimage = options[:datauriimage]
      @suppressheadingnumbers = options[:suppressheadingnumbers]
      @break_up_urls_in_tables = options[:breakupurlsintables]
      @suppressasciimathdup = options[:suppressasciimathdup]
      @aligncrosselements = options[:aligncrosselements]
      @modspecidentifierbase = options[:modspecidentifierbase]
      @sourcehighlighter = options[:sourcehighlighter]
      @source_theme = options[:source_theme]
      @output_formats = options[:output_formats] || {}
      # Opt-in: wrap unresolved cross-doc erefs in spans carrying their
      # bibitemid (data-bibitemid), so post-render tooling can resolve
      # them across separately rendered documents.
      @unresolved_eref_markers = options[:unresolved_eref_markers]
    end

    def init_arrangement(options)
      @sectionsplit = options[:sectionsplit] == "true"
      @bare = options[:bare]
      @semantic_xml_insert = options[:semanticxmlinsert] != "false"
      @log = options[:log]
      @log&.add_msg(log_messages)
    end

    def log_messages
      # rubocop:disable Naming/VariableNumber
      {
        STANDOC_36: { category: "Anchors",
                      error: "ID %s has already been used at line %s",
                      severity: 0 },
        # the presentation stage's restatement of the STANDOC_38 broken
        # xref check: a suppression rule for STANDOC_38 applies to it too
        ISODOC_1: { category: "Crossreferences",
                    error: "Anchor %s pointed to by %s " \
                           "is not defined in the document", severity: 1,
                    answers_to: %w(STANDOC_38) },
        ISODOC_2: { category: "Maths",
                    error: "Number formatting failed: %s", severity: 1 },
      }
      # rubocop:enable Naming/VariableNumber
    end

    def init_i18n(options)
      @i18nyaml = options[:i18nyaml]
      @punctuation = options[:punctuation]
      @lang = options[:language] || "en"
      @script = options[:script] || "Latn"
      @locale = options[:locale]
      @localizenumber = options[:localizenumber]
      # number-authority / number-authority-format: the opt-in publication
      # conventions for numbers (plurimath#657); unset, output is unchanged
      @number_authority = options[:number_authority]
      @number_authority_format = options[:number_authority_format]
      # decimal-sign: the byte the document's resolved DocumentStyle
      # decimal sign feeds the number formatter's `decimal` symbol as
      # (metanorma#1705); unset, the formatter is untouched
      @number_decimal_sign = options[:number_decimal_sign]
      @relatonrenderconfig = options[:relatonrenderconfig]
    end

    def init_locations(options)
      @libdir ||= File.expand_path("../output", __dir__)
      @baseassetpath = options[:baseassetpath]
      @workdir = options[:workdir]
      @workdir_owner = @workdir.nil?
      @sourcefilename = options[:sourcefilename]
      @files_to_delete = []
      @tempfile_cache = []
    end

    def init_processing
      @termdomain = ""
      @termexample = false
      @note = false
      @sourcecode = false
      @footnotes = []
      @comments = []
      @in_footnote = false
      @in_comment = false
      @in_table = false
      @in_figure = false
      @seen_footnote = Set.new
      @c = HTMLEntities.new
      @openmathdelim = "`"
      @closemathdelim = "`"
      @maxwidth = 1200
      @maxheight = 800
      @bookmarks_allocated = { "X" => true }
      @fn_bookmarks = {}
    end

    def init_fonts(options)
      @normalfontsize = options[:normalfontsize]
      @smallerfontsize = options[:smallerfontsize]
      @monospacefontsize = options[:monospacefontsize]
      @footnotefontsize = options[:footnotefontsize]
      @fontist_fonts = options[:fonts]
      @fontlicenseagreement = options[:fontlicenseagreement]
    end

    def init_covers(options)
      @header = options[:header]
      @htmlcoverpage = options[:htmlcoverpage]
      @wordcoverpage = options[:wordcoverpage]
      @htmlintropage = options[:htmlintropage]
      @wordintropage = options[:wordintropage]
      @scripts = options[:scripts]
      @scripts_pdf = options[:scripts_pdf]
      @scripts_override = options[:scripts_override]
    end

    def init_stylesheets(options)
      @htmlstylesheet_name = options[:htmlstylesheet]
      @wordstylesheet_name = options[:wordstylesheet]
      @htmlstylesheet_override_name = options[:htmlstylesheet_override]
      @wordstylesheet_override_name = options[:wordstylesheet_override]
      @standardstylesheet_name = options[:standardstylesheet]
    end

    def init_toc(options)
      @htmlToClevels = 2
      @wordToClevels = 2
      @tocfigures = options[:tocfigures]
      @toctables = options[:toctables]
      @tocrecommendations = options[:tocrecommendations]
      @tocexamples = options[:tocexamples]
    end

    AGENCIES = %w(ISO IEC ITU IETF NIST OGC IEEE BIPM BSI BS JIS IANA UN W3C
                  IHO CSA IEV)
      .freeze

    def agency?(text)
      self.class::AGENCIES.include?(text)
    end

    # Render a document identifier: its spaces become non-breaking, so the
    # identifier breaks nowhere. Character data needs no node walk and is
    # serialised as the text node a parse of it would hold.
    def docid_l10n(text, citation: true)
      text.nil? and return text
      docid_all_parts(text, citation)
      fragment_verbatim_text?(text) and
        return text_node_xml(text.gsub(/ /, "\u00a0"))
      # A publisher name in a citation may contain a bare ampersand (for
      # example "John Wiley & Sons, Inc"): escape ampersands that do not
      # already start a markup entity or character reference before reading
      # the value as an XML fragment. Likewise, a literal less-than in
      # character data (for example a URL after "&lt;" has been decoded)
      # must not be read as the start of an element tag.
      escaped = text.gsub(
        /&(?!(?:[A-Za-z_][A-Za-z0-9_.:-]*|#[0-9]+|#x[0-9A-Fa-f]+);)/,
        "&amp;",
      ).gsub(
        %r{<(?!/?[A-Za-z_][A-Za-z0-9_.:-]*(?:\s[^<>]*?)?/?>)},
        "&lt;",
      )
      x = Moxml.parse("<doc>#{escaped}</doc>").root
      (x.xpath(".//text()") - x.xpath(".//fn//text()")).each do |n|
        # Replace the text-node content directly: replacing the node with
        # a string parses that string as markup, turning decoded `<` (from
        # `&lt;`) into a bogus element.
        n.content = n.text.gsub(/ /, "\u00a0")
      end
      to_xml(x.children)
    end

    def docid_all_parts(text, citation)
      if citation
        text.sub!(%r{\p{Zs}\(all\p{Zs}parts\)}, "")
      else
        @i18n.all_parts && !citation and
          text.gsub!(/all\p{Zs}parts/, @i18n.all_parts.downcase)
      end
    end

    DOCID_PUBLISHER_TOKENS = {
      "IEEE" => /\A(?:\d{2}\s)?(?:ANSI|AIEE|ASA|NACE|IRE|ISO|IEC|AMPP|USAS)\b/,
    }.freeze

    def docid_prefix(prefix, docid)
      docid = "#{prefix} #{docid}" if prefix && !omit_docid_prefix(prefix) &&
        !/^#{prefix}\b/.match(docid) && !publisher_token?(prefix, docid)
      docid_l10n(docid, citation: false)
    end

    def publisher_token?(prefix, docid)
      self.class::DOCID_PUBLISHER_TOKENS[prefix]&.match?(docid) || false
    end

    def omit_docid_prefix(prefix)
      prefix.nil? || prefix.empty? and return true
      %w(ISO IEC IEV ITU W3C BIPM NIST BSI CEN EASC csd metanorma
         repository metanorma-ordinal author-date title
         biblio-tag-display).include? prefix
    end

    def connectives_spans(text)
      text.gsub("<conn>", "<span class='fmt-conn'>")
        .gsub("</conn>", "</span>")
        .gsub("<enum-comma>", "<span class='fmt-enum-comma'>")
        .gsub("</enum-comma>", "</span>")
        .gsub("<comma>", "<span class='fmt-comma'>")
        .gsub("</comma>", "</span>")
    end
  end
end
end
