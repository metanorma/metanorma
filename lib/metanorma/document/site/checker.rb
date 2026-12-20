# frozen_string_literal: true

require "cgi"
require "fileutils"
require "json"
require "tmpdir"
require_relative "builder"
require_relative "check_resolver"

module Metanorma
  module Document
    module Site
      # The gate without the site (to-site --check): the same pages are
      # rendered and the same links and files checked, but nothing is written
      # and only one member's model is held at a time, so a collection too
      # large to build at once can still be checked. A member that cannot be
      # rendered is listed in failed_members and fails the gate.
      class Checker < Builder
        Page = Struct.new(:document_key)

        # Takes every page and asset and keeps none.
        module NoOutput
          def self.write(*); end

          def self.copy(*); end
        end

        # What a page shows and no link or file depends on: its printed
        # numbers, which label the whole document anew for every page, and
        # the navigation, which lists every page on every page.
        module Bare
          private

          def flavor_numbering = nil

          def site_nav(_page) = ""
        end

        class Member < Builder
          private

          def new_renderer(document)
            super.extend(Bare)
          end
        end

        # source is a CollectionLoader::Source whose documents were not parsed.
        # jobs processes check members side by side.
        def initialize(source, flavor: nil, jobs: 1) # rubocop:disable Lint/MissingSuper
          @source = source
          @flavor = flavor
          @jobs = Process.respond_to?(:fork) ? jobs.to_i.clamp(1, source.files.size) : 1
          @member_files = source.files
          @collection_files = source.root && CollectionFiles.new(source.root)
          @resolver = CheckResolver.new(source.files.keys, members: source.files,
                                                           files: @collection_files)
          @missing_assets = []
          @failed = []
          @pages = []
        end

        def check(out_dir = nil)
          Dir.mktmpdir("to-site-check") do |dir|
            check_members(dir)
            @source.files.each_key.with_index { |key, index| absorb(dir, key, index) }
          end
          @resolver.settle
          served = ((@collection_files&.carried || []) + @resolver.used_files).uniq.sort
          report = make_report(@pages, served)
          report.failed_members = @failed
          write_report(report, out_dir) if out_dir
          report
        end

        private

        # Each member's result goes to its own file in dir. Largest members
        # first, dealt in turn, so the processes finish close together.
        def check_members(dir)
          queue = @source.files.to_a.each_with_index
            .sort_by { |(_, file), _| -File.size(file) }
          return queue.each { |(key, file), index| check_member(dir, key, file, index) } if @jobs == 1

          workers = Array.new(@jobs) do |worker|
            fork do
              queue.each_with_index do |((key, file), index), turn|
                check_member(dir, key, file, index) if turn % @jobs == worker
              end
              exit!(0)
            end
          end
          workers.each { |pid| Process.wait(pid) }
        end

        def check_member(dir, key, file, index)
          warn "to-site --check: #{index + 1}/#{@source.files.size} #{key}"
          member = member_builder(key, file)
          nodes = member.write_pages(NoOutput)
          result = { resolver: @resolver.leave(member.page_ids),
                     assets: member.missing_assets, pages: nodes.size }
          File.binwrite(File.join(dir, index.to_s), Marshal.dump(result))
        rescue StandardError, SystemStackError => e
          File.binwrite(File.join(dir, index.to_s), Marshal.dump({ error: e.class.name }))
        end

        # A member without a result was lost with its process.
        def absorb(dir, key, index)
          path = File.join(dir, index.to_s)
          result = File.file?(path) ? Marshal.load(File.binread(path)) : { error: "no result" } # rubocop:disable Security/MarshalLoad
          return @failed << { document: key, error: result[:error] } if result[:error]

          @resolver.absorb(result[:resolver])
          @missing_assets.concat(result[:assets])
          @pages.concat(Array.new(result[:pages]) { Page.new(key) })
        end

        def member_builder(key, file)
          collection = DocumentCollection::Root.new(
            doc_container: [DocumentCollection::DocContainer.new(id: key)],
          )
          Member.new(collection,
                     documents: { key => CollectionLoader.parse(file, @flavor) },
                     directories: { key => File.dirname(file) },
                     files: @member_files, flavor: @flavor, resolver: @resolver)
        end

        def broken_fragments
          @resolver.broken
        end

        def write_report(report, out_dir)
          FileUtils.mkdir_p(out_dir)
          OutputWriter.new(File.expand_path(out_dir))
            .write("site-report.json", JSON.pretty_generate(report.to_h))
        end
      end
    end
  end
end
