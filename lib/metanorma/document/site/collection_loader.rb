# frozen_string_literal: true

require "delegate"
require "moxml"
require "leptris"
require "yaml"
require_relative "stream_builder"
require_relative "checker"

module Metanorma
  module Document
    module Site
      # Reads the input of `to-site` and builds the site. The input is either
      # a <metanorma-collection> file, whose entries name each document's
      # presentation XML in fileref (relative to the collection file), or one
      # presentation XML file, which becomes a one-document site. It can also
      # be the output folder of a suma or metanorma build: its
      # collection.presentation.xml when that names the members' files, else
      # every documents/<member>/*.presentation.xml, in the order of the
      # build manifest (collection-output.yaml, option --manifest) when given.
      module CollectionLoader
        module_function

        # Bounded member parallelism for `to-site` when --jobs is not given:
        # members read side by side, capped like the collection renderer's
        # pool so a large machine is not oversubscribed.
        DEFAULT_JOBS = 4

        # What a build needs: the collection, each member's parsed model,
        # source folder and presentation XML path (all by member key), and the
        # collection's title when the input names one.
        Source = Struct.new(:collection, :documents, :directories, :files,
                            :title, :root, keyword_init: true)

        # Both read the members one at a time, so none is parsed here.
        def build(options)
          source = load(options, parse: false)
          jobs = options.jobs || DEFAULT_JOBS
          return check(source, options, jobs) if options.check

          site = load_site(options)
          StreamBuilder.new(source, **builder_options(options, jobs, site))
            .build(options.output)
        end

        def builder_options(options, jobs, site)
          {
            flavor: options.flavor, jobs: jobs, site: site,
            theme: load_theme(options, site),
            cache_dir: cache_dir(options)
          }
        end

        def check(source, options, jobs)
          Checker.new(source, flavor: options.flavor, jobs: jobs)
            .check(options.output)
        end

        def cache_dir(options)
          options.cache_dir if options.respond_to?(:cache_dir)
        end

        # The site config named by --site, or a site.yaml beside a build
        # folder. A collection built without one keeps the plain index.
        def load_site(options)
          if options.respond_to?(:site) && options.site
            return SiteConfig.from_file(options.site)
          end

          input = options.input
          return unless input && File.directory?(input)

          candidate = File.join(input, "site.yaml")
          SiteConfig.from_file(candidate) if File.file?(candidate)
        end

        # The --theme value, else the site config's theme. A named theme is
        # loaded through the HTML theme registry; a missing or unknown theme
        # raises rather than silently rendering the default one.
        def load_theme(options, site)
          name = options.respond_to?(:theme) && options.theme
          name = site&.theme if name.nil? || name.to_s.empty?
          return if name.nil? || name.to_s.empty?

          require "metanorma/html"
          Html::Theme.load(name)
        end

        # parse: false leaves the members' models (Source#documents) nil.
        def load(options, parse: true)
          options = Unparsed.new(options) unless parse
          path = File.expand_path(options.input)
          return load_directory(File.realpath(path), options).tap { |source| source.root = File.realpath(path) } if File.directory?(path)

          collection = parse_collection(path)
          source = if collection
                     load_collection(path, collection, options)
                   else
                     load_single(path, options)
                   end
          source.title ||= manifest(options)&.dig("manifest", "title")
          source
        end

        def load_directory(dir, options)
          listed = File.join(dir, "collection.presentation.xml")
          if File.file?(listed) && lists_presentation_files?(listed)
            collection = parse_collection(listed)
            if collection && documents_of(Array(collection.entry)).any?
              source = load_collection(listed, collection, options)
              source.title ||= manifest(options)&.dig("manifest", "title")
              return source
            end
          end

          load_discovered(dir, options)
        end

        # suma's collection.presentation.xml names each member's semantic XML
        # and every attachment, and embeds them all (hundreds of megabytes on
        # a large collection): such a folder is read from documents/ instead.
        # Streamed, and only up to the embedded documents.
        def lists_presentation_files?(path)
          File.open(path) do |io|
            reader = Moxml::Reader.new(io)
            while reader.read
              next unless reader.node_type == Moxml::Reader::TYPE_ELEMENT
              name = reader.name.to_s.split(":").last
              break if name == "doc-container"

              file = name == "entry" && reader["fileref"]
              next if !file || reader["attachment"] == "true"

              return file.end_with?(".presentation.xml")
            end
          end
          true
        rescue Moxml::ParseError, Leptris::XML::ParseError
          true
        end

        # A build folder without a collection XML: one document per member
        # folder, keyed by the folder's name.
        def load_discovered(dir, options)
          found = Dir.glob(File.join(dir, "documents", "*", "*.presentation.xml"))
            .group_by { |file| File.basename(File.dirname(file)) }
            .transform_values(&:min)
          raise ArgumentError, "No documents/<member>/*.presentation.xml in #{dir}" if found.empty?

          manifest = manifest(options)
          files = found.sort_by { |key, _| member_order(key, manifest) }.to_h
          collection = DocumentCollection::Root.new(
            doc_container: files.keys.map { |key| DocumentCollection::DocContainer.new(id: key) },
          )
          Source.new(collection: collection,
                     documents: models(files, options),
                     directories: files.transform_values { |file| File.dirname(file) },
                     files: files, title: manifest&.dig("manifest", "title"))
        end

        # Manifest entries name each member's collection.yml
        # ("documents/<member>/collection.yml"); the member's folder is its key.
        def member_order(key, manifest)
          listed = Array(manifest&.dig("manifest", "entry")).map do |entry|
            File.basename(File.dirname(entry["file"].to_s))
          end
          [listed.index(key) || listed.size, key.scan(/\d+|\D+/).map { |p| p.match?(/\d/) ? [0, p.to_i] : [1, p] }]
        end

        def manifest(options)
          return unless options.respond_to?(:manifest) && options.manifest

          YAML.safe_load_file(options.manifest, permitted_classes: [Date, Time], aliases: true)
        end

        # The file is a collection when it reads as one: the typed collection
        # model finds entries or document containers at its root, whatever
        # comments, prefixes or namespaces come first. Any other file, such as
        # a presentation document, has neither.
        def parse_collection(path)
          collection = DocumentCollection::Root.from_xml(File.read(path))
          collection if Array(collection.entry).any? || Array(collection.doc_container).any?
        rescue Lutaml::Model::Error
          nil
        end

        def load_collection(path, collection, options)
          refs = documents_of(Array(collection.entry))
          if Array(collection.doc_container).empty?
            collection.doc_container = refs.map do |entry|
              DocumentCollection::DocContainer.new(id: entry.target)
            end
          end
          # One resolved path per member: it is both what is parsed and the
          # folder its relative images are read from.
          dir = File.dirname(path)
          files = refs.to_h { |entry| [entry.target, File.expand_path(entry.fileref, dir)] }
          Source.new(collection: collection,
                     documents: models(files, options),
                     directories: files.transform_values { |file| File.dirname(file) },
                     files: files, title: title_of(collection))
        end

        def title_of(collection)
          title = Array(collection.bibdata&.title).first
          text = PlainText.call(title).to_s.strip
          text.empty? ? nil : text
        end

        # Options of a load whose caller parses the members itself.
        class Unparsed < SimpleDelegator; end

        def models(files, options)
          return if options.is_a?(Unparsed)

          files.transform_values { |file| parse(file, options.flavor) }
        end

        def load_single(path, options)
          key = File.basename(path).sub(/\..*\z/, "")
          collection = DocumentCollection::Root.new(
            doc_container: [DocumentCollection::DocContainer.new(id: key)],
          )
          Source.new(collection: collection, documents: models({ key => path }, options),
                     directories: { key => File.dirname(path) }, files: { key => path })
        end

        # Entries nest; the ones that name a file are the documents.
        def documents_of(entries)
          entries.flat_map do |entry|
            own = entry.fileref.to_s.empty? ? [] : [entry]
            own + documents_of(Array(entry.entry))
          end
        end

        def parse(path, flavor)
          model_class(path, flavor).from_xml(File.read(path))
        end

        # The root model class of a member; naming it loads its flavor.
        def model_class(path, flavor)
          step = Mirror::Output::Pipeline::Steps::ParseXml.new
          # infer_flavor answers "" for an absolute path with a leading "/".
          inferred = step.infer_flavor(path).to_s
          named = flavor || (inferred.empty? ? "standoc" : inferred)
          canonical = CLI.canonical_flavor(named).to_s
          name = canonical.empty? ? named : canonical
          step.flavor_class(name)
        end
      end
    end
  end
end
