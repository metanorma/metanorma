# frozen_string_literal: true

require "digest"
require "json"
require "pathname"
require "tmpdir"
require "zlib"
require_relative "builder"
require_relative "build_cache"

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

          # The relative images this member's model carries, as written.
          def image_sources
            images_in(@graph.roots.first.model).filter_map do |image|
              source = image.source.to_s
              source if !source.empty? && UrlSafety.relative?(source)
            end
          end

          # Every file this member wrote to the output folder: its pages and
          # the images it copied there.
          def written_files
            pages = @page_ids.keys
            assets = @placed.values.filter_map { |placed| placed[:file] }
            (pages + assets).uniq
          end

          # What relative file links resolved to, to revalidate a cached result
          # when files beside the documents appear or disappear.
          def file_link_evidence
            { "used" => @resolver.used_files.uniq,
              "missing" => @resolver.missing_files.uniq }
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
        # jobs members are read side by side. cache_dir persists each member's
        # index and page records across builds (default: BuildCache's).
        # rubocop:disable-next Lint/MissingSuper, Metrics/ParameterLists
        def initialize(source, flavor: nil, jobs: 1, site: nil, theme: nil,
                       cache_dir: nil)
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
          @cache = BuildCache.new(cache_dir || BuildCache::DEFAULT_DIRNAME)
        end

        # The index comes first, so that a member that cannot be read leaves no
        # output folder behind. Cached index records skip parsing; the members
        # whose pages are stale are parsed before the output folder exists.
        def build(out_dir)
          @out_dir = File.expand_path(out_dir)
          Dir.mktmpdir("to-site-models") do |dir|
            @models = dir
            prepare(each_member { |key| index_record(key) })
            super
          end
        end

        # Returns one entry per page written, for the report.
        def write_pages(writer)
          @writer = writer
          results = @keys.map { |key| @cached_results[key] } if all_cached?
          results ||= each_member { |key| page_result(key, writer) }
          absorb(results)
        end

        private

        def prepare(records)
          @records = records.to_h { |record| [record[:key], record] }
          @index = Index.new(records)
          @index_digest = index_digest(records)
          @members_digest = members_digest
          @site_digest = site_digest
          @theme_digest = theme_digest
          prepare_pending_pages
        end

        # A member whose index record was cached still has its pages checked
        # against the output folder. When they are stale the member is parsed
        # now, before the output folder exists.
        def prepare_pending_pages
          @cached_results = {}
          @page_closures = {}
          pending = @keys.reject { |key| @records.fetch(key)[:parsed] }
          return if pending.empty?

          outcomes = each_member(pending) { |key| resume_member(key) }
          outcomes.each { |outcome| absorb_outcome(outcome) }
        end

        def absorb_outcome(outcome)
          @page_closures[outcome[:key]] = outcome[:closure]
          @cached_results[outcome[:key]] = outcome[:result] if outcome[:result]
        end

        def resume_member(key)
          closure = page_closure(key, @records.fetch(key))
          cached = cached_page(key, closure)
          parse_and_save(key, @member_files.fetch(key)) unless cached
          { key: key, closure: closure, result: cached }
        end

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

        def index_record(key)
          file = @member_files.fetch(key)
          xml_digest = Digest::SHA256.hexdigest(File.binread(file))
          flavor = CollectionLoader.model_class(file, @flavor).name
          closure = index_closure(key, xml_digest, flavor)
          cached_index_record(key, closure, xml_digest, flavor) ||
            build_index_record(key, closure, xml_digest, flavor)
              .merge(parsed: true)
        end

        def cached_index_record(key, closure, xml_digest, flavor)
          cached = @cache.read(:index, key, closure,
                               { "xml_digest" => xml_digest,
                                 "flavor" => flavor })
          return unless cached

          record = decode_index(cached)
          record&.merge(parsed: false)
        end

        def index_closure(key, xml_digest, flavor)
          BuildCache.key("index", key, xml_digest, flavor, BuildCache.engine)
        end

        def build_index_record(key, closure, xml_digest, flavor)
          builder = member(key)
          record = builder.index_entry.merge(xml_digest: xml_digest,
                                             flavor: flavor,
                                             images: builder.image_sources)
          @cache.write(:index, key, closure, index_payload(record))
          record
        end

        def index_payload(record)
          record.slice(:anchors, :root, :suffix, :title, :xml_digest, :flavor,
                       :images).transform_keys(&:to_s)
        end

        def decode_index(data)
          return unless data.is_a?(Hash) && index_fields_valid?(data)

          { key: data["key"], anchors: data["anchors"], root: data["root"],
            suffix: data["suffix"], title: data["title"],
            xml_digest: data["xml_digest"], flavor: data["flavor"],
            images: data["images"] }
        end

        def index_fields_valid?(data)
          required_index_strings?(data) && optional_index_strings?(data) &&
            image_sources_valid?(data["images"]) &&
            anchors_valid?(data["anchors"])
        end

        def required_index_strings?(data)
          %w[root xml_digest flavor].all? do |name|
            data[name].is_a?(String)
          end
        end

        def optional_index_strings?(data)
          optional_string?(data["suffix"]) &&
            optional_string?(data["title"])
        end

        def image_sources_valid?(images)
          images.is_a?(Array) && images.all?(String)
        end

        def anchors_valid?(anchors)
          anchors.is_a?(Hash) &&
            anchors.all? { |id, pair| anchor_entry?(id, pair) }
        end

        def optional_string?(value)
          value.nil? || value.is_a?(String)
        end

        def anchor_entry?(id, pair)
          id.is_a?(String) && pair.is_a?(Array) && pair.size == 2 &&
            pair.all?(String)
        end

        # Cross-member links resolve against every member's anchors and page
        # files; titles are not a dependency of another member's pages.
        def index_digest(records)
          data = records.map { |record| index_targets(record) }
            .sort_by { |entry| entry["key"] }
          Digest::SHA256.hexdigest(JSON.generate(data))
        end

        def index_targets(record)
          { "key" => record[:key], "root" => record[:root],
            "suffix" => record[:suffix],
            "anchors" => record[:anchors].sort_by { |id, _| id } }
        end

        def members_digest
          data = @keys.sort.map do |key|
            [key, member_path(@member_files.fetch(key)),
             @collection_files ? "root" : "single"]
          end
          Digest::SHA256.hexdigest(JSON.generate(data))
        end

        def member_path(file)
          path = File.expand_path(file)
          return path unless @source.root

          Pathname.new(path)
            .relative_path_from(Pathname.new(@source.root)).to_s
        end

        def site_digest
          return "none" unless @site

          Digest::SHA256.hexdigest(JSON.generate(ModelTree.snapshot(@site)))
        end

        def theme_digest
          return "none" unless @theme

          value = [@theme.class.name, ModelTree.snapshot(@theme),
                   theme_resources]
          Digest::SHA256.hexdigest(JSON.generate(value))
        end

        def theme_resources
          theme_dirs.flat_map do |dir|
            Dir.glob(File.join(dir, "**", "*"), File::FNM_DOTMATCH)
              .select { |path| File.file?(path) }.sort.map do |path|
                [Pathname.new(path).relative_path_from(Pathname.new(dir)).to_s,
                 BuildCache.file_digest(path)]
              end
          end
        end

        def theme_dirs
          [@theme.theme_dir, *Array(@theme.inherited_theme_dirs)]
            .compact.uniq
        end

        def all_cached?
          @cached_results.size == @keys.size
        end

        def page_result(key, writer)
          @cached_results[key] || render_member_to_cache(key, writer)
        end

        def render_member_to_cache(key, writer)
          record = @records.fetch(key)
          closure = @page_closures.fetch(key) { page_closure(key, record) }
          builder = member(key, @index)
          result = builder.render_member(writer)
          store_page(key, closure, builder, result)
          result
        end

        def page_closure(key, record)
          BuildCache.key(
            "pages", key, record[:xml_digest], record[:flavor],
            @flavor.to_s, BuildCache.engine, @site_digest, @theme_digest,
            @index_digest, @members_digest,
            assets_closure(key, record[:images]),
            ENV.fetch("SOURCE_DATE_EPOCH", "")
          )
        end

        def assets_closure(key, images)
          dir = File.dirname(@member_files.fetch(key))
          Array(images).map do |source|
            path = File.expand_path(source, dir)
            [source, BuildCache.file_digest(path) || "missing"]
          end
        end

        def cached_page(key, closure)
          data = @cache.read(:pages, key, closure)
          return unless data
          return unless cache_files_intact?(data["files"])
          return unless file_links_current?(data["file_links"])

          decode_result(data["result"])
        end

        def cache_files_intact?(files)
          return false unless files.is_a?(Hash)
          return false if files.any? && !Dir.exist?(@out_dir)

          files.all? { |relative, digest| output_digest(relative) == digest }
        end

        def output_digest(relative)
          return unless relative.is_a?(String)

          path = File.expand_path(relative, @out_dir)
          return unless path.start_with?("#{@out_dir}#{File::SEPARATOR}")
          return if File.symlink?(path)

          BuildCache.file_digest(path)
        end

        def file_links_current?(evidence)
          return false unless evidence.is_a?(Hash)

          used = evidence["used"]
          missing = evidence["missing"]
          file_lists_valid?(used, missing) &&
            used.all? { |file| used_file_present?(file) } &&
            missing.all? { |entry| missing_file_absent?(entry) }
        end

        def file_lists_valid?(used, missing)
          used.is_a?(Array) && missing.is_a?(Array)
        end

        def used_file_present?(file)
          root = @collection_files&.root
          return false unless root && file.is_a?(String)

          File.file?(File.join(root, file))
        end

        def missing_file_absent?(entry)
          return false unless entry.is_a?(String) && @collection_files

          key = @member_files.keys.select { |k| entry.start_with?("#{k}: ") }
            .max_by(&:length)
          return false unless key

          target = entry.delete_prefix("#{key}: ")
          dir = File.dirname(@member_files.fetch(key))
          @collection_files.locate(target, dir) == :missing
        end

        def store_page(key, closure, builder, result)
          files = written_digests(builder.written_files)
          return unless files

          @cache.write(:pages, key, closure,
                       { "files" => files,
                         "file_links" => builder.file_link_evidence,
                         "result" => encode_result(result) })
        end

        def written_digests(files)
          files.to_h do |relative|
            digest = output_digest(relative)
            return nil unless digest

            [relative, digest]
          end
        end

        def encode_result(result)
          { "key" => result[:key],
            "front" => encode_lists(result[:front]),
            "sections" => encode_lists(result[:sections]),
            "page_ids" => encode_page_ids(result[:page_ids]),
            "assets" => encode_assets(result[:assets]),
            "pages" => result[:pages],
            "duplicates" => encode_duplicates(result[:duplicates]),
            "generated" => result[:generated] }
        end

        def encode_lists(lists)
          LISTS.to_h do |list|
            value = lists.fetch(list)
            [list.to_s, encode_list(list, value)]
          end
        end

        def encode_list(list, value)
          list == :links ? value.map { |link| encode_link(link) } : value
        end

        def encode_link(link)
          { "node" => link.node.document_key, "target" => link.target,
            "status" => link.status.to_s, "href" => link.href,
            "citation" => link.citation ? true : false,
            "target_node" => encode_target(link.target_node),
            "fragment" => link.fragment }
        end

        def encode_target(node)
          node && [node.document_key, node.file]
        end

        def encode_page_ids(page_ids)
          page_ids.to_h { |file, ids| [file, ids.to_a] }
        end

        def encode_assets(assets)
          assets.map do |asset|
            { "document" => asset[:document], "source" => asset[:source] }
          end
        end

        def encode_duplicates(duplicates)
          duplicates.map do |entry|
            { "document" => entry[:document], "id" => entry[:id],
              "class" => entry[:class] }
          end
        end

        def decode_result(data)
          return unless data.is_a?(Hash) && result_fields_valid?(data)

          lists = decode_both_lists(data)
          result_payload(data, lists) if lists
        rescue KeyError, TypeError, NoMethodError
          nil
        end

        def result_payload(data, lists)
          { key: data["key"], front: lists[0], sections: lists[1],
            page_ids: decode_page_ids(data["page_ids"]),
            assets: decode_assets(data["assets"]),
            pages: data["pages"],
            duplicates: decode_duplicates(data["duplicates"]),
            generated: data["generated"] }
        end

        def result_fields_valid?(data)
          data["key"].is_a?(String) && data["page_ids"].is_a?(Hash) &&
            data["assets"].is_a?(Array) && data["duplicates"].is_a?(Array) &&
            data["pages"].is_a?(Integer) && data["generated"].is_a?(Integer)
        end

        def decode_both_lists(data)
          front = decode_lists(data["front"])
          sections = decode_lists(data["sections"])
          [front, sections] if front && sections
        end

        def decode_lists(data)
          return unless data.is_a?(Hash)

          LISTS.to_h do |list|
            value = data[list.to_s]
            return unless value.is_a?(Array)

            [list, list == :links ? value.map { |l| decode_link(l) } : value]
          end
        end

        def decode_link(data)
          LinkResolver::Link.new(
            node: Remote.new(data.fetch("node")), target: data.fetch("target"),
            status: data.fetch("status").to_sym, href: data["href"],
            citation: data["citation"], fragment: data["fragment"],
            target_node: decode_target(data["target_node"])
          )
        end

        def decode_target(pair)
          return unless pair.is_a?(Array) && pair.size == 2

          Remote.new(pair[0], pair[1])
        end

        def decode_page_ids(data)
          data.to_h do |file, ids|
            raise TypeError unless file.is_a?(String) && ids.is_a?(Array)

            [file, Set.new(ids)]
          end
        end

        def decode_assets(assets)
          assets.map do |asset|
            { document: asset.fetch("document"),
              source: asset.fetch("source") }
          end
        end

        def decode_duplicates(duplicates)
          duplicates.map do |entry|
            { document: entry.fetch("document"), id: entry.fetch("id"),
              class: entry.fetch("class") }
          end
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

        # The block's result for every member in keys, in that order. The first
        # member to fail stops the rest.
        def each_member(keys = @keys, &block)
          return keys.map(&block) unless self.class.fork?

          Dir.mktmpdir("to-site") { |dir| run_workers(keys, dir, &block) }
        end

        def run_workers(keys, dir)
          results = Array.new(keys.size)
          running = {}
          keys.each_with_index do |key, index|
            reap(running, dir, results, keys) while running.size >= @jobs
            running[fork_worker(File.join(dir, index.to_s)) { yield key }] = index
          end
          reap(running, dir, results, keys) until running.empty?
          results
        ensure
          stop(running)
        end

        # Waits on this build's own processes only: a caller's other children
        # are its own to collect.
        def reap(running, dir, results, keys)
          pid = running.keys.find { |child| Process.wait(child, Process::WNOHANG) }
          return sleep(0.05) unless pid

          index = running.delete(pid)
          results[index] = result_of(dir, index, keys)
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
        def result_of(dir, index, keys)
          path = File.join(dir, index.to_s)
          unless File.file?(path)
            raise "the process reading #{keys[index]} ended without a result"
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
