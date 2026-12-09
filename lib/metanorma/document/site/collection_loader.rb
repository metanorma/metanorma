# frozen_string_literal: true

require_relative "builder"

module Metanorma
  module Document
    module Site
      # Reads the input of `to-site` and builds the site. The input is either
      # a <metanorma-collection> file, whose entries name each document's
      # presentation XML in fileref (relative to the collection file), or one
      # presentation XML file, which becomes a one-document site.
      module CollectionLoader
        module_function

        def build(options)
          collection, documents, directories = load(options)
          Builder.new(collection, documents: documents,
                                  directories: directories,
                                  flavor: options.flavor)
            .build(options.output)
        end

        def load(options)
          path = File.expand_path(options.input)
          if File.read(path, 4096).include?("<metanorma-collection")
            load_collection(path, options.flavor)
          else
            load_single(path, options.flavor)
          end
        end

        def load_collection(path, flavor)
          collection = DocumentCollection::Root.from_xml(File.read(path))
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
          [collection,
           files.transform_values { |file| parse(file, flavor) },
           files.transform_values { |file| File.dirname(file) }]
        end

        def load_single(path, flavor)
          key = File.basename(path).sub(/\..*\z/, "")
          collection = DocumentCollection::Root.new(
            doc_container: [DocumentCollection::DocContainer.new(id: key)],
          )
          [collection, { key => parse(path, flavor) },
           { key => File.dirname(path) }]
        end

        # Entries nest; the ones that name a file are the documents.
        def documents_of(entries)
          entries.flat_map do |entry|
            own = entry.fileref.to_s.empty? ? [] : [entry]
            own + documents_of(Array(entry.entry))
          end
        end

        def parse(path, flavor)
          step = Mirror::Output::Pipeline::Steps::ParseXml.new
          # infer_flavor answers "" for an absolute path with a leading "/".
          inferred = step.infer_flavor(path).to_s
          named = flavor || (inferred.empty? ? "standoc" : inferred)
          canonical = CLI.canonical_flavor(named).to_s
          name = canonical.empty? ? named : canonical
          step.flavor_class(name).from_xml(File.read(path))
        end
      end
    end
  end
end
