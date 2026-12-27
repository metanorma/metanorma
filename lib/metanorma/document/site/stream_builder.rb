# frozen_string_literal: true

require "tmpdir"
require "zlib"
require_relative "builder"

module Metanorma
  module Document
    module Site
      # Builds the same site as Builder, holding one member's model at a
      # time. A first pass records what other members can link to; a second
      # renders each member against that index. Every member is read in a
      # process of its own, because Ruby keeps the memory a model used until
      # its process ends. Parsing is the slow part, so the first pass saves
      # each model for the second, which loads it many times faster.
      class StreamBuilder < Builder
        # A member or one of its pages, as seen from outside that member.
        Remote = Struct.new(:document_key, :file)
        Entry = Struct.new(:node, :fragment)
        Page = Struct.new(:document_key)
        Tally = Struct.new(:duplicates, :generated)
        NoGraph = Struct.new(:roots)

        # What a resolver collects, in the order the report lists it.
        LISTS = %i[links used_files missing_files unmapped_hotspots
                   source_relative].freeze

        class Addresses < PageAddresses
          def file(node)
            node.is_a?(Remote) ? node.file : super
          end
        end

        # Every member's anchors as {id => [page file, fragment]}.
        class Index
          attr_reader :titles

          def initialize(members)
            @members = members.to_h { |member| [member[:key], member] }
            @titles = members.map { |member| [member[:root], member[:title]] }
          end

          def entry(key, id)
            member = @members[key]
            return unless member

            anchors, suffix = member.values_at(:anchors, :suffix)
            found = anchors[id]
            found ||= anchors["#{id}#{suffix}"] if suffix && !id.end_with?(suffix)
            found && Entry.new(Remote.new(key, found.first), found.last)
          end

          def document(key)
            member = @members[key]
            member && Remote.new(key, member[:root])
          end
        end

        # One member's resolver: its own anchors from its graph, every other
        # member's from the index.
        class MemberResolver < LinkResolver
          def initialize(index:, members:, files:)
            super(nil, registry: nil, addresses: nil, members: members,
                       files: files)
            @index = index
          end

          # The builder hands over the graph whose nodes it renders.
          def enter(graph)
            @graph = graph
            @addresses = Addresses.new(graph)
            @registry = AnchorRegistry.new(graph)
          end

          private

          def find_entry(key, id)
            super || @index.entry(key, id)
          end

          def find_document(key)
            super || @index.document(key)
          end
        end

        # The members' results together, for the report.
        class Totals < LinkResolver
          def initialize(members:, files:)
            super(nil, registry: Tally.new([], []), addresses: nil,
                       members: members, files: files)
          end

          def absorb(part)
            LISTS.each { |list| instance_variable_get("@#{list}").concat(part[list]) }
          end

          def absorb_registry(member)
            registry.duplicates.concat(member[:duplicates])
            registry.generated.concat(Array.new(member[:generated]))
          end
        end

        class Member < Builder
          def index_entry
            root = @graph.roots.first
            key = root.document_key
            anchors = @resolver.registry.entries_of(key).transform_values do |entry|
              [@addresses.file(entry.node), entry.fragment]
            end
            { key: key, anchors: anchors, root: @addresses.file(root),
              suffix: @resolver.registry.id_suffix(key),
              title: document_title(root) }
          end

          # The member's pages, with what the report needs of them as plain
          # data. The document page is apart from the section pages: the
          # report lists every document page's links first.
          def render_member(writer)
            @writer = writer
            place_images
            @graph.roots.each { |root| write_page(root) }
            front = taken
            @graph.nodes.each { |node| write_page(node) }
            { key: @graph.roots.first.document_key, front: front,
              sections: taken(front), page_ids: @page_ids,
              assets: @missing_assets,
              pages: @graph.roots.size + @graph.nodes.size,
              duplicates: @resolver.registry.duplicates,
              generated: @resolver.registry.generated.size }
          end

          private

          def taken(before = nil)
            LISTS.to_h do |list|
              all = @resolver.instance_variable_get("@#{list}")
              part = all.drop(before ? before[list].size : 0)
              [list, list == :links ? part.map { |link| plain(link) } : part]
            end
          end

          # A link without the models its nodes hold.
          def plain(link)
            @own ||= Remote.new(link.node.document_key)
            target = link.target_node && link.fragment &&
              Remote.new(link.target_node.document_key,
                         @addresses.file(link.target_node))
            LinkResolver::Link.new(node: @own, target: link.target,
                                   status: link.status, citation: link.citation,
                                   target_node: target, fragment: link.fragment)
          end
        end

        def self.fork?
          Process.respond_to?(:fork)
        end

        # source is a CollectionLoader::Source whose documents were not parsed.
        # jobs members are read side by side.
        def initialize(source, flavor: nil, jobs: 1, site: nil, theme: nil) # rubocop:disable Lint/MissingSuper
          @source = source
          @flavor = flavor
          @site = site
          @theme = theme
          @jobs = [jobs.to_i, 1].max
          @keys = container_keys(source.collection)
          @member_files = source.files
          @collection_files = source.root && CollectionFiles.new(source.root)
          @title = source.title
          @addresses = Addresses.new(NoGraph.new([]))
          @resolver = Totals.new(members: source.files, files: @collection_files)
          @missing_assets = []
          @page_ids = {}
        end

        # The index comes first, so that a member that cannot be read leaves no
        # output folder behind.
        def build(out_dir)
          Dir.mktmpdir("to-site-models") do |dir|
            @models = dir
            @index = Index.new(each_member { |key| member(key).index_entry })
            super
          end
        end

        # Returns one entry per page written, for the report.
        def write_pages(writer)
          @writer = writer
          results = each_member do |key|
            member(key, @index).render_member(writer)
          end
          absorb(results)
        end

        private

        def container_keys(collection)
          keys = Array(collection.doc_container).map(&:id)
          if keys.any? { |key| key.to_s.empty? } || keys.uniq.size != keys.size
            raise ArgumentError, "Document container IDs must be nonempty and unique"
          end

          keys
        end

        def absorb(results)
          %i[front sections].each do |part|
            results.each { |result| @resolver.absorb(result[part]) }
          end
          results.flat_map do |result|
            @resolver.absorb_registry(result)
            @missing_assets.concat(result[:assets])
            @page_ids.merge!(result[:page_ids])
            Array.new(result[:pages]) { Page.new(result[:key]) }
          end
        end

        def member(key, index = nil)
          file = @member_files.fetch(key)
          collection = DocumentCollection::Root.new(
            doc_container: [DocumentCollection::DocContainer.new(id: key)],
          )
          resolver = index && MemberResolver.new(index: index,
                                                 members: @member_files,
                                                 files: @collection_files)
          Member.new(collection,
                     documents: { key => index ? restore(key, file) : parse_and_save(key, file) },
                     directories: { key => File.dirname(file) },
                     files: @member_files, flavor: @flavor, resolver: resolver,
                     site: @site, theme: @theme)
        end

        def saved(key)
          File.join(@models, @keys.index(key).to_s)
        end

        def parse_and_save(key, file)
          model = CollectionLoader.parse(file, @flavor)
          begin
            data = Marshal.dump(model)
            File.binwrite(saved(key), Zlib::Deflate.deflate(data, Zlib::BEST_SPEED))
          rescue TypeError, SystemCallError
            # A model that cannot be saved, or a disk too full to hold it,
            # means parsing again; a partly written file must not be read.
            FileUtils.rm_f(saved(key))
          end
          model
        end

        # The file is this build's own, in its own temporary folder.
        def restore(key, file)
          path = saved(key)
          return CollectionLoader.parse(file, @flavor) unless File.file?(path)

          CollectionLoader.model_class(file, @flavor)
          data = Zlib::Inflate.inflate(File.binread(path))
          File.delete(path)
          load_model(data) || CollectionLoader.parse(file, @flavor)
        end

        # nil when this process cannot read the model back, for one because a
        # class in it is only loaded by parsing.
        def load_model(data)
          Marshal.load(data) # rubocop:disable Security/MarshalLoad
        rescue ArgumentError, NameError
          nil
        end

        # The block's result for every member, in collection order. The first
        # member to fail stops the rest.
        def each_member(&block)
          return @keys.map(&block) unless self.class.fork?

          Dir.mktmpdir("to-site") { |dir| run_workers(dir, &block) }
        end

        def run_workers(dir)
          results = Array.new(@keys.size)
          running = {}
          @keys.each_with_index do |key, index|
            reap(running, dir, results) while running.size >= @jobs
            running[fork_worker(File.join(dir, index.to_s)) { yield key }] = index
          end
          reap(running, dir, results) until running.empty?
          results
        ensure
          stop(running)
        end

        # Waits on this build's own processes only: a caller's other children
        # are its own to collect.
        def reap(running, dir, results)
          pid = running.keys.find { |child| Process.wait(child, Process::WNOHANG) }
          return sleep(0.05) unless pid

          index = running.delete(pid)
          results[index] = result_of(dir, index)
        end

        def stop(running)
          running.to_h.each_key do |pid|
            Process.kill(:KILL, pid)
            Process.wait(pid)
          rescue Errno::ESRCH, Errno::ECHILD
            next
          end
        end

        # The result appears whole or not at all.
        def fork_worker(path)
          fork do
            outcome = begin
              [:ok, yield]
            rescue StandardError, SystemStackError => e
              [:error, e]
            end
            File.binwrite("#{path}.part", dump(outcome))
            File.rename("#{path}.part", path)
          ensure
            exit!(0)
          end
        end

        def dump(outcome)
          Marshal.dump(outcome)
        rescue TypeError
          Marshal.dump([:error, RuntimeError.new(outcome.last.inspect)])
        end

        # A member without a result was lost with its process.
        def result_of(dir, index)
          path = File.join(dir, index.to_s)
          unless File.file?(path)
            raise "the process reading #{@keys[index]} ended without a result"
          end

          status, value = Marshal.load(File.binread(path)) # rubocop:disable Security/MarshalLoad
          raise value if status == :error

          value
        end

        def cover_documents
          @index.titles
        end

        def fragment_missing?(link)
          return false unless link.target_node && link.fragment

          !@page_ids.fetch(link.target_node.file, Set.new)
            .include?(Metanorma::Utils.escape_html(link.fragment))
        end
      end
    end
  end
end
