# frozen_string_literal: true

require "optparse"
require "json"
require "fileutils"
require_relative "../../metanorma/core"

module Metanorma
  module Document
    class CLI
      class Error < StandardError; end

      ToMirrorOptions = Struct.new(
        :xml_path,
        :output,
        :flavor,
        :id_strategy,
        :title,
        keyword_init: true,
      )

      ToHtmlOptions = Struct.new(
        :xml_path,
        :output,
        :flavor,
        :headless,
        keyword_init: true,
      )

      ToSiteOptions = Struct.new(
        :input,
        :output,
        :check,
        :jobs,
        :flavor,
        :manifest,
        :site,
        :theme,
        :cache_dir,
        keyword_init: true,
      )

      # Bounded default for to-site member workers (>1 so members read side by
      # side), capped like the collection renderer's member pool.
      DEFAULT_JOBS = 4

      ValidateOptions = Struct.new(
        :xml_path,
        :output,
        :flavor,
        :model_parse,
        keyword_init: true,
      )

      MergeBilingualOptions = Struct.new(
        :zh_path,
        :en_path,
        :output,
        keyword_init: true,
      )

      CollectionOptions = Struct.new(
        :action,
        :config,
        :graph,
        :root,
        :source_roots,
        :compile,
        :compile_dir,
        :flavor,
        :force_compile,
        :compile_cache,
        :output,
        :kind,
        :destination_root,
        :report,
        keyword_init: true,
      )

      def self.run(argv)
        command = argv.shift
        case command
        when "to-mirror"
          to_mirror(argv)
        when "to-html"
          to_html(argv)
        when "merge-bilingual"
          merge_bilingual(argv)
        when "validate"
          validate(argv)
        when "to-site"
          to_site(argv)
        when "collection"
          collection(argv)
        when nil, "-h", "--help"
          puts usage
        else
          raise Error, "Unknown command: #{command}"
        end
      end

      def self.to_mirror(argv)
        options = parse_to_mirror_options(argv)
        execute_to_mirror(options)
      end

      def self.parse_to_mirror_options(argv)
        options = ToMirrorOptions.new(output: nil, flavor: nil,
                                      id_strategy: nil, title: nil)

        parser = OptionParser.new do |opts|
          opts.banner = "Usage: metanorma to-mirror <xml_path> [options]"

          opts.on("-o", "--output PATH",
                  "Output JSON path (default: stdout)") do |path|
            options.output = path
          end

          opts.on("-f", "--flavor FLAVOR",
                  "Document flavor (default: auto-detect)") do |flavor|
            options.flavor = flavor
          end

          opts.on("--id-strategy STRATEGY",
                  "ID strategy: preserve (default), positional") do |strategy|
            case strategy
            when "positional"
              options.id_strategy = Mirror::IdStrategy::Positional.new
            when "preserve"
              options.id_strategy = Mirror::IdStrategy::Preserve.new
            else
              raise Error,
                    "Unknown ID strategy: #{strategy}. Use 'preserve' or 'positional'."
            end
          end

          opts.on("--title TITLE", "Document title override") do |title|
            options.title = title
          end
        end

        parser.parse!(argv)

        xml_path = argv.shift
        raise Error, "XML path required" unless xml_path
        raise Error, "File not found: #{xml_path}" unless File.exist?(xml_path)

        options.xml_path = xml_path
        options
      end

      def self.execute_to_mirror(options)
        pipeline = Mirror::Output::Pipeline.new(
          xml_path: options.xml_path,
          flavor: options.flavor,
          title: options.title,
          id_strategy: options.id_strategy,
        )
        guide = pipeline.process

        json = Mirror::Serialization::JsonSerializer.serialize_pretty(guide.content)
        write_output(json, options.output)
      end

      def self.write_output(json, output_path)
        if output_path
          FileUtils.mkdir_p(File.dirname(output_path))
          File.write(output_path, json)
        else
          $stdout.puts(json)
        end
      end

      def self.validate(argv)
        options = parse_validate_options(argv)
        checks = []
        checks << check_encoding(options)
        checks << check_wellformed(options)
        checks << check_document_kind(options)
        checks << check_model_parse(options) if options.model_parse

        report = {
          "file" => options.xml_path,
          "valid" => checks.all? { |c| c["status"] == "pass" },
          "checks" => checks,
        }
        payload = JSON.pretty_generate(report)
        if options.output
          File.write(options.output, payload)
        else
          puts payload
        end
        report["valid"] ? 0 : 1
      end

      def self.parse_validate_options(argv)
        opts = ValidateOptions.new(model_parse: false)
        parser = OptionParser.new do |o|
          o.on("--out FILE") { |v| opts.output = v }
          o.on("--flavor NAME") { |v| opts.flavor = v }
          o.on("--model-parse") { opts.model_parse = true }
        end
        parser.parse!(argv)
        opts.xml_path = argv.shift
        raise Error, "Usage: metanorma validate FILE [--out FILE] [--flavor NAME] [--model-parse]" if opts.xml_path.nil?

        opts
      end

      # Byte-level UTF-8 validity, streamed in chunks: no full-document
      # materialization for the common valid case.
      def self.check_encoding(options)
        result = { "check" => "encoding", "status" => "pass" }
        base = 0
        carry = +""
        File.open(options.xml_path, "rb") do |f|
          while (bytes = f.read(1 << 20))
            chunk = carry + bytes
            # Keep a potential partial multibyte sequence for the next
            # round; a complete chunk must validate cleanly.
            cut = chunk.bytesize - 3
            cut = 0 if cut.negative?
            rest = chunk.byteslice(0, cut)
            rest.force_encoding("UTF-8")
            unless rest.valid_encoding?
              result["status"] = "fail"
              result["error"] = "invalid UTF-8 byte sequence"
              result["byte"] = base
              return result
            end
            base += rest.bytesize
            carry = chunk.byteslice(cut, chunk.bytesize - cut) || +""
          end
        end
        carry.force_encoding("UTF-8")
        unless carry.empty? || carry.valid_encoding?
          result["status"] = "fail"
          result["error"] = "invalid UTF-8 byte sequence (tail)"
          result["byte"] = base
          return result
        end
        result
      end

      # Well-formedness via the moxml/leptris parser (the fast engine;
      # never the XSLT snapshot machinery).
      def self.check_wellformed(options)
        result = { "check" => "wellformed", "status" => "pass" }
        begin
          require "moxml"
          doc = Moxml.new.parse(File.read(options.xml_path))
          result["root"] = doc.root&.name
        rescue StandardError => e
          result["status"] = "fail"
          result["error"] = e.message.to_s[0, 300]
        end
        result
      end

      # Presentation vs semantic root detection (presentation inputs
      # are the render contract; semantic roots need the compile).
      def self.check_document_kind(options)
        result = { "check" => "document_kind", "status" => "pass" }
        begin
          require "moxml"
          doc = Moxml.new.parse(File.read(options.xml_path))
          root = doc.root
          type = nil
          root&.attributes&.each { |k, v| type = v if k == "type" }
          result["kind"] = type || "unspecified"
          result["root"] = root&.name
        rescue StandardError => e
          result["status"] = "fail"
          result["error"] = e.message.to_s[0, 300]
        end
        result
      end

      # Full model parse through the flavor registry (catch-all fast
      # path): model-level contract violations surface here.
      def self.check_model_parse(options)
        result = { "check" => "model_parse", "status" => "pass" }
        begin
          require_relative "../html"
          flavor = options.flavor&.to_sym
          renderer = Metanorma::Html::StandardRenderer.new(flavor: flavor)
          renderer.parse(File.read(options.xml_path))
        rescue StandardError => e
          result["status"] = "fail"
          result["error"] = "#{e.class}: #{e.message}"[0, 300]
        end
        result
      end

      def self.to_html(argv)
        options = parse_to_html_options(argv)
        execute_to_html(options)
      end

      def self.parse_to_html_options(argv)
        options = ToHtmlOptions.new(output: nil, flavor: nil, headless: false)

        parser = OptionParser.new do |opts|
          opts.banner = "Usage: metanorma to-html <xml_path> [options]"

          opts.on("-o", "--output PATH",
                  "Output HTML path (default: stdout)") do |path|
            options.output = path
          end

          opts.on("--headless", "Emit the body layout inside a div without a head") do
            options.headless = true
          end

          opts.on("-f", "--flavor FLAVOR",
                  "Document flavor (default: auto-detect)") do |flavor|
            options.flavor = flavor
          end
        end

        parser.parse!(argv)

        xml_path = argv.shift
        raise Error, "XML path required" unless xml_path
        raise Error, "File not found: #{xml_path}" unless File.exist?(xml_path)

        options.xml_path = xml_path
        options
      end

      def self.execute_to_html(options)
        # Metanorma::Html is autoloaded from metanorma/document.
        # Resolve tastes before the mirror parser's class-name lookup:
        # a taste uses its base model while retaining its own HTML theme.
        step = Mirror::Output::Pipeline::Steps::ParseXml.new
        requested = options.flavor || step.infer_flavor(options.xml_path)
        flavor = canonical_flavor(requested).to_s
        doc = step.flavor_class(flavor).from_xml(File.read(options.xml_path))
        theme = taste_theme(requested)
        html = Html::Generator.generate(doc, headless: options.headless,
                                             theme: theme)
        write_output(html, options.output)
      end

      # An explicit taste name ("iala", "wmo") selects the taste's own
      # theme. The model class is the base flavor's, and the renderer
      # otherwise picks a taste theme only from the bibdata publisher
      # abbreviation, so the name given on the command line would be
      # lost once canonical_flavor maps it to the base ("iho"). Returns
      # nil for base flavors, names without a theme, and no flavor.
      def self.taste_theme(name)
        return nil unless name && canonical_flavor(name) != name.to_s

        Html::Theme.load(name)
      rescue ArgumentError
        nil
      end

      # Merge a zh/en rendered HTML pair into the side-by-side bilingual
      # reader (Metanorma::Document::Bilingual).
      def self.merge_bilingual(argv)
        options = parse_merge_bilingual_options(argv)
        options.output ||= Bilingual.default_output_path(options.zh_path)
        zh_path = options.zh_path
        en_path = options.en_path
        zh_html = File.read(zh_path)
        en_html = File.read(en_path)
        alternates = Bilingual.pair_alternates(zh_path, en_path,
                                               zh_html, en_html)
        merger = Bilingual::Merger.new(zh_html, en_html,
                                       alternates: alternates)
        html = merger.merge
        FileUtils.mkdir_p(File.dirname(options.output))
        File.write(options.output, html)
        puts "#{options.output}: #{merger.summary}"
        html
      end

      def self.parse_merge_bilingual_options(argv)
        options = MergeBilingualOptions.new
        OptionParser.new do |opts|
          opts.banner = "Usage: metanorma merge-bilingual <zh.html> <en.html> -o OUT [options]"
          opts.on("-o", "--output PATH",
                  "Output HTML path (default: <stem>-bilingual.html)") do |path|
            options.output = path
          end
        end.parse!(argv)
        options.zh_path = argv.shift
        options.en_path = argv.shift
        raise Error, "zh HTML path required" unless options.zh_path
        raise Error, "en HTML path required" unless options.en_path
        raise Error, "File not found: #{options.zh_path}" unless File.exist?(options.zh_path)
        raise Error, "File not found: #{options.en_path}" unless File.exist?(options.en_path)

        options
      end

      # Tastes carry no model classes of their own: the mirror pipeline's
      # dispatch requires metanorma/<flavor>/document, so a taste name
      # ("wmo") silently falls back to the Standoc root and the flavor
      # walk then misses the taste's renderer. Follow the base_flavor
      # chain to the owning model ("wmo" -> "iho"); unknown names pass
      # through untouched.
      def self.add_cache_dir_option(opts, options)
        opts.on("--cache-dir DIR",
                "Persistent build cache directory " \
                "(default: .metanorma-site-cache)") do |dir|
          options.cache_dir = dir
        end
      end

      def self.to_site(argv)
        options = parse_to_site_options(argv)
        require_relative "site/collection_loader"
        # A site build is long and almost all Ruby, so YJIT shortens it, for
        # a little more memory.
        RubyVM::YJIT.enable if defined?(RubyVM::YJIT.enable)
        report = Site::CollectionLoader.build(options)
        puts JSON.pretty_generate(report.to_h)
        report.failed? ? 1 : 0
      end

      def self.parse_to_site_options(argv)
        options = ToSiteOptions.new(jobs: DEFAULT_JOBS)
        OptionParser.new do |opts|
          opts.banner = "Usage: metanorma to-site <input.xml | build folder> -o OUTDIR [options]"
          opts.on("--check", "Gate only: resolve links and files one member at a time, " \
                             "writing no pages (only site-report.json, when -o is given)") do
            options.check = true
          end
          opts.on("--jobs N", Integer,
                  "Members read side by side " \
                  "(default: #{DEFAULT_JOBS})") do |jobs|
            options.jobs = jobs
          end
          opts.on("-o", "--output DIR", "Output directory (required without --check)") { |dir| options.output = dir }
          opts.on("-f", "--flavor FLAVOR", "Document flavor (default: auto-detect)") do |flavor|
            options.flavor = flavor
          end
          opts.on("-m", "--manifest FILE", "Build manifest (collection-output.yaml): member order and title") do |file|
            options.manifest = file
          end
          opts.on("--site FILE", "Site configuration YAML: theme, chrome, hero and sponsors") do |file|
            options.site = file
          end
          opts.on("--theme THEME", "HTML theme for the pages (default: the site config's theme)") do |theme|
            options.theme = theme
          end
          add_cache_dir_option(opts, options)
        end.parse!(argv)
        options.input = argv.shift
        raise Error, "Input path required" unless options.input
        raise Error, "File not found: #{options.input}" unless File.exist?(options.input)
        raise Error, "File not found: #{options.manifest}" if options.manifest && !File.file?(options.manifest)
        raise Error, "File not found: #{options.site}" if options.site && !File.file?(options.site)
        raise Error, "Output directory required (-o OUTDIR)" unless options.output || options.check

        options
      end

      def self.collection(argv)
        action = argv.shift
        case action
        when "validate", "plan", "build"
          collection_action(action, argv)
        when nil, "-h", "--help"
          puts collection_usage
          0
        else
          raise Error, "Unknown collection command: #{action}"
        end
      end

      def self.collection_action(action, argv)
        options = parse_collection_options(argv, action)
        pipeline = collection_pipeline(options)
        case action
        when "validate"
          result = pipeline.validate
          report = JSON.parse(result.to_json)
          report["valid"] = result.valid?
          write_collection_report(JSON.pretty_generate(report),
                                  options.report)
          result.valid? ? 0 : 1
        when "plan"
          summary = pipeline.plan(output: options.output,
                                  kind: options.kind)
          write_collection_report(collection_json(summary), options.report)
          summary.valid? ? 0 : 1
        when "build"
          result = pipeline.build(
            output: options.output,
            kind: options.kind,
            destination_root: options.destination_root,
          )
          write_collection_report(collection_json(result.summary),
                                  options.report)
          result.valid? ? 0 : 1
        end
      end

      def self.collection_pipeline(options)
        Collection::Pipeline.load(
          config_path: options.config,
          graph_path: options.graph,
          root: options.root,
          source_roots: options.source_roots,
          compile: options.compile,
          compile_dir: options.compile_dir,
          compile_flavor: options.flavor,
          compile_force: options.force_compile,
          compile_cache: options.compile_cache,
        )
      end

      def self.collection_json(summary)
        JSON.pretty_generate(JSON.parse(summary.to_json))
      end

      def self.write_collection_report(json, path)
        if path
          FileUtils.mkdir_p(File.dirname(path))
          File.write(path, json)
        end
        puts json
      end

      def self.parse_collection_options(argv, action)
        options = CollectionOptions.new(
          action: action, source_roots: {}, compile: false,
          compile_cache: true
        )
        OptionParser.new do |opts|
          opts.banner = "Usage: metanorma collection #{action} " \
                        "--config FILE [options]"
          opts.on("--config FILE",
                  "Static rendering configuration (rendering.yml)") do |file|
            options.config = file
          end
          opts.on("--graph FILE",
                  "Serialized collection graph document (used instead of " \
                  "source adapters)") do |file|
            options.graph = file
          end
          opts.on("--root DIR",
                  "Pipeline root (default: the configuration directory)") do |dir|
            options.root = dir
          end
          opts.on("--source-root NAME=DIR",
                  "Local checkout for a configured source (repeatable)") do |value|
            name, dir = value.split("=", 2)
            if name.to_s.empty? || dir.to_s.empty?
              raise Error, "--source-root expects NAME=DIR"
            end

            options.source_roots[name] = dir
          end
          opts.on("--compile",
                  "Compile source documents to presentation XML models " \
                  "before planning or building") do
            options.compile = true
          end
          opts.on("--compile-dir DIR",
                  "Directory for compiled presentation XML models") do |dir|
            options.compile_dir = dir
          end
          opts.on("--flavor NAME",
                  "Compilation flavor override (default: the source's " \
                  ":mn-document-class: attribute)") do |name|
            options.flavor = name
          end
          opts.on("--force-compile",
                  "Recompile even when the presentation XML is current") do
            options.force_compile = true
          end
          opts.on("--no-compile-cache",
                  "Do not reuse previously compiled presentation XML") do
            options.compile_cache = false
          end
          if %w[plan build].include?(action)
            opts.on("--output NAME", "Build a single named output") do |name|
              options.output = name
            end
            opts.on("--kind KIND",
                    "Select outputs by kind (site-spa, site-static, pdf, " \
                    "document)") do |kind|
              options.kind = kind
            end
          end
          if action == "build"
            opts.on("--destination-root DIR",
                    "Directory output destinations resolve against") do |dir|
              options.destination_root = dir
            end
          end
          opts.on("--report FILE", "Write the JSON report to FILE") do |file|
            options.report = file
          end
        end.parse!(argv)
        raise Error, "--config is required" if options.config.to_s.empty?

        options
      end

      def self.collection_usage
        <<~USAGE
          Usage: metanorma collection <action> --config FILE [options]

          Actions:
            validate   Validate the static rendering configuration, sources,
                       graph and profiles
            plan       Resolve views, layouts, profiles, destinations and
                       routes without writing files
            build      Build outputs (site-spa, site-static) from the
                       collection graph and SiteModel

          Common options:
            --config FILE          Static rendering configuration
            --graph FILE           Serialized collection graph document
            --root DIR             Pipeline root (default: config directory)
            --source-root NAME=DIR Local checkout for a configured source
            --compile              Compile source documents to presentation XML
            --compile-dir DIR      Compiled presentation XML directory
            --flavor NAME          Compilation flavor override
            --force-compile        Recompile current presentation XML
            --no-compile-cache     Do not reuse compiled presentation XML
            --output NAME          One output (plan, build)
            --kind KIND            Outputs of one kind (plan, build)
            --destination-root DIR Output destination root (build)
            --report FILE          Write the JSON report to FILE
        USAGE
      end

      def self.canonical_flavor(flavor)
        return flavor unless flavor

        require_relative "../../metanorma/core"
        begin
          # Taste entries live in metanorma-taste; without it the table
          # has no taste rows and taste2flavor cannot resolve.
          require "metanorma-taste" # soft-require: LoadError-guarded optional
        rescue LoadError
          nil
        end
        Metanorma::Core::FlavorLoader.taste2flavor(flavor).to_s
      rescue LoadError, NameError
        flavor
      end

      def self.usage
        <<~USAGE
          Usage: metanorma <command> [options]

          Commands:
            to-mirror    Convert presentation XML to mirror JSON
            to-html      Render presentation XML to standalone HTML
            merge-bilingual
                         Merge a zh/en rendered HTML pair into the side-by-side
                         bilingual reader with a zh/en/both toggle
            to-site      Build a multi-page site (one page per section) from a
                         collection XML or a single presentation XML
            collection   Validate, plan or build a collection site from the
                         static rendering configuration
            validate     Standalone diagnostics: encoding, well-formedness,
                         document kind, optional model parse (JSON report)

          Run `metanorma <command> --help` for command-specific options.
        USAGE
      end
    end
  end
end
