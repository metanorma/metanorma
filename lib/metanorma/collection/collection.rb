require "relaton"
require "relaton/bib"
require "tmpdir"
require_relative "../image"
require_relative "../../metanorma/utils"
require "moxml"
require_relative "util/util"
require_relative "change_set"
require_relative "util/disambig_files"
require_relative "config/bibdata_parser"
require_relative "config/config"
require_relative "config/manifest"
require_relative "helpers"

module Metanorma
  class FileNotFoundException < StandardError; end

  class AdocFileNotFoundException < StandardError; end

  # One or more collection members failed to render (#586)
  class RenderFailureException < StandardError; end

  # Metanorma collection of documents
  class Collection
    attr_reader :file, :prefatory, :final

    # @return [Array<String>] documents-inline to inject the XML into
    #   the collection manifest; documents-external to keeps them outside
    attr_accessor :directives, :documents, :bibdatas, :coverpage,
                  :coverpage_pdf_portfolio, :dirname,
                  :disambig, :manifest, :bibdata, :compile, :config
    # Change-aware build (metanorma-cli#495): files changed since the
    # :changed_since git ref; nil for a normal build.
    attr_reader :change_set

    # @param file [String] path to source file
    # @param config [Metanorma::Collection::Config]
    # @param documents [Hash<String, Metanorma::Collection::Document>]
    # @param changed_since [String, nil] git ref: unchanged AsciiDoc members
    #   with an existing XML are not recompiled, and render keeps the output
    #   of unchanged members
    def initialize(**args)
      @file = args[:file]
      @dirname = File.expand_path(File.dirname(@file)) # feeds @manifest
      @change_set = ChangeSet.for(args[:changed_since], @dirname) # feeds @manifest
      @novalid = args[:novalid] || args[:no_valid] # feeds @manifest
      @documents = args[:documents] || {} # feeds initialize_directives, initialize_docs
      @bibdatas = args[:documents] || {}
      initialize_vars
      diagnostics_on_abort { initialize_collection(args[:config]) }
    end

    # The steps that can load the flavor gem (Manifest, validate_flavor),
    # run under diagnostics_on_abort by initialize.
    def initialize_collection(config)
      initialize_config(config)
      initialize_directives
      initialize_docs
      validate_flavor(flavor)
    end

    def initialize_docs
      @documents.merge! @manifest.documents
      @bibdatas.merge! @manifest.documents
      @documents.transform_keys { |k| Util::key(k) }
      @bibdatas.transform_keys { |k| Util::key(k) }
    end

    def initialize_vars
      @log = Metanorma::Utils::Log.new
      @log.suppress_log = { severity: 4, category: [], error_ids: [],
                            locations: [] }
      @compile = Metanorma::Compile.new(log: @log) # feeds @manifest
      @disambig = Util::DisambigFiles.new
    end

    def initialize_config(config)
      @config = config
      @directives = (config.directive || []).dup # feeds initialize_directives
      @bibdata = config.bibdata
      @prefatory = config.prefatory_content
      @final = config.final_content
      @manifest = ::Metanorma::Collection::Manifest
        .new(config.manifest, self, @dirname,
             novalid: @novalid) # feeds initialize_directives
      @format = config.format.map(&:to_sym)
      @format&.empty? and @format = nil
    end

    def initialize_directives
      d = @directives.each_with_object({}) { |x, m| m[x.key] = x.value }
      @coverpage = d["coverpage"]
      @coverpage_pdf_portfolio = d["coverpage-pdf-portfolio"]
      @coverpage_style = d["coverpage-style"]
      @flavor = d["flavor"]
      if (@documents.any? || @manifest) && !d.key?("documents-inline") &&
          !d.key?("documents-external")
        @directives << ::Metanorma::Collection::Config::Directive
          .new(key: "documents-inline")
      end
    end

    def validate_flavor(flavor)
      @compile.load_flavor(flavor)
    end

    # Writes <collection dir>/<manifest basename>.diagnostics.json.
    def clean_exit
      @log.write_diagnostics(File.join(@dirname, File.basename(@file, ".*")))
    end

    # A flavor gem that fails to load emits its :parse Diagnostic to
    # @log (through @compile, or the Renderer's Compile) and aborts;
    # write the log before the abort unwinds, so the Diagnostic and its
    # backtrace reach <manifest>.diagnostics.json.
    def diagnostics_on_abort
      yield
    rescue SystemExit
      clean_exit
      raise
    end

    # Serialize the collection under the leptris XML adapter, scoped to
    # this call so other members rendering in the worker pool are not
    # affected.
    #
    # @return [String] XML
    def to_xml
      c = ::Metanorma::Collection::Config::Config
        .new(directive: @directives, bibdata: @bibdata,
             manifest: @manifest.config, documents: doc_containers,
             prefatory_content: @prefatory, final_content: @final)
      c.collection = self
      ::Lutaml::Model::Config.with_adapter(xml: :leptris) { c.to_xml }
    end

    # Populate the Config#documents collection with DocContainer wrappers.
    # Only emit them when the `documents-inline` directive is set; otherwise
    # the manifest's <entry fileref=…> already references them externally.
    def doc_containers
      @directives.detect { |d| d.key == "documents-inline" } or return []
      @documents.each_with_index.map do |(_, d), idx|
        ::Metanorma::Collection::Config::DocContainer.new(
          id: format("doc%<index>09d", index: idx),
          content: doccontainer1_inner(d),
        )
      end
    end

    # Inner XML of a single <doc-container> as a string. The body is either
    # the document's <metanorma> presentation root (with its own xmlns) or
    # an attachment payload.
    def doccontainer1_inner(doc)
      context = Moxml.new
      document = context.build(&:wrapper)
      wrapper = document.root
      if doc.attachment
        doc.bibitem and wrapper.add_child(doc.bibitem.root.to_xml)
        attachment = document.create_element("attachment")
        attachment.add_child(
          document.create_text(Metanorma::Image.datauri(doc.file)),
        )
        wrapper.add_child(attachment)
      else
        metanorma = doc.to_xml wrapper
        metanorma["flavor"] = Util::taste2flavor(flavor)
      end
      wrapper.children.map(&:to_xml).join
    end

    def render(opts)
      render_opts(opts)
      cr = diagnostics_on_abort do
        ::Metanorma::Collection::Renderer.render self, opts
      end
      clean_exit
      render_failures_abort(cr)
      cr
    end

    def render_opts(opts)
      opts[:format].nil? || opts[:format].empty? and
        opts[:format] = @format || [:html]
      opts[:log] = @log
      opts[:flavor] = @flavor
      opts.key?(:changed_since) or opts[:changed_since] = @change_set
      output_folder(opts)
    end

    # A member whose rendering fails no longer lets the collection
    # report success with the document missing from the output (#586).
    # Every member is rendered before aborting, so one run reports all
    # failures; the raise makes callers (CLI, suma) exit non-zero. Runs
    # after clean_exit so the failures are in the written log.
    def render_failures_abort(renderer)
      f = renderer.fatal_errors
      f.empty? and return
      raise RenderFailureException.new(
        "Collection render failed for #{f.size} document(s):\n" +
        f.join("\n"),
      )
    end

    def output_folder(opts)
      opts[:output_folder] ||= config.output_folder
      opts[:output_folder] && !Pathname.new(opts[:output_folder]).absolute? and
        opts[:output_folder] = File.join(@dirname, opts[:output_folder])
      warn opts[:output_folder]
    end

    # @param elm [String] 'prefatory' or 'final'
    # @param builder [Moxml::Builder]
    def content_to_xml(elm, builder)
      (cnt = send(elm)) or return
      @compile.load_flavor(Util::taste2flavor(flavor))
      out = prefatory_parse(
        Util::asciidoc_dummy_header(
          docidentifier: dummy_header_docidentifier,
        ) + cnt.strip,
      )
      tag = builder.doc.create_element("#{elm}-content")
      tag.add_child(out)
      builder.doc.root = tag
      tag
    end

    # Pick a real docidentifier value for the prefatory dummy header so
    # the flavor's metadata_id has something pubid-parseable to put into
    # the bibdata, instead of falling back to its (Liquid-templated)
    # docid_template (issue #558). Prefer the first manifest document's
    # docidentifier (concrete, e.g. "IHO S-97"); fall back to the
    # collection's own (which may carry suffixes like "(all parts)" that
    # pubid won't parse). Both candidates are wrapped because the
    # bibitem field may be a parsed Relaton BibliographicItem in some
    # phases and a Nokogiri::XML::Document in others.
    def dummy_header_docidentifier
      first_doc_docid || @bibdata&.docidentifier&.first&.content
    end

    def first_doc_docid
      bib = documents.values.first&.bibitem or return nil
      if bib.respond_to?(:docidentifier)
        bib.docidentifier&.first&.content
      elsif bib.respond_to?(:at) # Nokogiri (rendering-phase shape)
        # Use local-name() so the match works regardless of whether the
        # rendering-phase document carries a default namespace, without
        # tripping Nokogiri's "undefined namespace prefix" error when
        # it doesn't.
        bib.at("//*[local-name()='docidentifier']")&.text
      end
    end

    # @param cnt [String] prefatory/final content
    # @return [String] XML
    def prefatory_parse(cnt)
      x = prefatory_parse_semantic(cnt)
      Dir.mktmpdir("mn-prefatory") do |dir|
        filepath = File.join(dir, "foo.presentation.xml")
        c1 = Util::isodoc_create(Util::taste2flavor(@flavor), @manifest.lang,
                                 @manifest.script, x,
                                 presxml: true).convert(filepath, x, true)
        presxml = Moxml.parse(c1, strict: false).native
        prefatory_extract_xml(presxml)
      end
    end

    def prefatory_extract_xml(presxml)
      body = presxml.at("//xmlns:sections")
      body.at("//xmlns:p[@class = 'zzSTDTitle1']")&.remove
      body.text.to_s.strip.empty? and body = presxml.at("//xmlns:preface")
      body.at("//xmlns:clause[@type = 'toc']")&.remove
      body.children.to_xml
    end

    def prefatory_parse_semantic(cnt)
      require_relative "../document"
      flavor_id = Util::taste2flavor(flavor).to_sym
      x = Metanorma::Input::Document.new.build_document(
        cnt, nil, flavor_id, type: flavor_id, novalid: true,
        log: Metanorma::Utils::Log.new,
      )
      x.xpath("//xmlns:clause").each { |n| n["unnumbered"] = true }
      b = x.at("//xmlns:bibdata")
      prefatory_parse_fix_bibdata(b)
      # The collection bibdata fills the chunk's missing fields, but its
      # edition is stripped first: the collection's edition belongs to
      # the collection document and must never enter the chunk — merging
      # it in produced bibitems with two <edition> elements that abort
      # relaton re-parses (relaton/relaton-db#149).
      collection_bib = Moxml.parse(@bibdata.to_xml(bibdata: true),
                                   strict: false)
      collection_bib.xpath("//*[local-name()='edition']").each(&:remove)
      merged = ::Metanorma::Standoc::Cleanup::MergeBibitems
        .new(b.to_xml, collection_bib.root.to_xml).merge.to_noko
      b.children = merged.children.map(&:to_xml).join
      x
    end

    # Stop standoc ownerless copyright from breaking Relaton parse of bibdata
    def prefatory_parse_fix_bibdata(bibdata)
      if cop = bibdata.at("//xmlns:copyright")
        cop.at("./xmlns:owner") or
          cop.children.first.previous =
            "<owner><organization><name>SDO</name></organization></owner>"
      end
      bibdata
    end

    def flavor
      @flavor ||= fetch_flavor || "standoc"
    end

    # TODO: retrieve flavor based on @bibdata publisher when lookup implemented
    # Will still infer based on docid, but will validate it before proceeding
    def fetch_flavor
      docid = @bibdata&.docidentifier&.first or return
      f = docid.type&.downcase || docid.content&.sub(/\s.*$/,
                                                     "")&.downcase or return
      f = Util::taste2flavor(f)
      require ::Metanorma::Compile.new.stdtype2flavor_gem(f)
      f
    rescue LoadError, NameError
      nil
    end
  end
end
