# frozen_string_literal: true

require "pathname"
require_relative "url_safety"

module Metanorma
  module Document
    module Site
      # The files of a build folder that are not documents: the schema pages,
      # plain schemas and attachments a collection builds beside its members.
      # They are not parsed. Folders named in CARRIED are copied whole, any
      # other file a page links to is copied when the link is met, and what is
      # left behind is listed with a reason. Links inside carried HTML pages
      # are checked against what the site holds (a regular expression over
      # these asset pages, never over document XML).
      class CollectionFiles
        CARRIED = %w[schema_docs plain_schemas attachments].freeze
        REFERENCE = /\b(?:href|src)\s*=\s*(?:"([^"]*)"|'([^']*)')/i
        PAGE = /\.html?\z/i
        # Script text caught between quotes ('" + url + "#"') is not a link.
        NOT_A_URL = /["'+\s{}<>]/

        attr_reader :root

        def initialize(root)
          @root = File.realpath(root)
        end

        # Carried files, relative to the root, in path order.
        def carried
          @carried ||= CARRIED.flat_map do |folder|
            Dir.glob(File.join(@root, folder, "**", "*"), File::FNM_DOTMATCH)
              .select { |path| File.file?(path) }
              .map { |path| relative(path) }
          end.sort
        end

        def carried_counts
          carried.group_by { |path| path.split("/").first }.transform_values(&:size)
        end

        # The file a link names, as a path relative to the root; :missing
        # when it names a place under the root where there is no file; nil
        # when it leads outside the root.
        def locate(target, from_dir)
          path = target.to_s.split("#", 2).first.to_s.split("?", 2).first.to_s
          return if path.empty? || !UrlSafety.relative?(path)

          full = File.expand_path(Metanorma::Utils.uri_component_decode(path), from_dir)
          return unless full.start_with?("#{@root}#{File::SEPARATOR}")
          return :missing unless File.file?(full)

          relative(full)
        end

        # Every relative reference of a carried page that the site cannot
        # serve: the target is absent, or exists only as a file left behind.
        def broken_in(page, served)
          dir = File.dirname(File.join(@root, page))
          references(File.read(File.join(@root, page))).filter_map do |target|
            found = locate(target, dir)
            "#{page}: #{target}" if found == :missing || (found && !served.include?(found))
          end.uniq
        end

        # Files not carried and not served, with the reason each is left out.
        def left_behind(served, members)
          Dir.glob(File.join(@root, "**", "*"), File::FNM_DOTMATCH)
            .select { |path| File.file?(path) }
            .map { |path| relative(path) }
            .reject { |path| served.include?(path) || members.include?(path) }
            .sort.map { |path| { path: path, reason: reason(path) } }
        end

        private

        def relative(full)
          Pathname.new(full).relative_path_from(Pathname.new(@root)).to_s
        end

        def references(html)
          html.scan(REFERENCE).map { |double, single| Metanorma::Utils.unescape_html(double || single) }
            .reject { |target| target.empty? || target.start_with?("#") || target.match?(NOT_A_URL) }
        end

        def reason(path)
          return "replaced by the generated cover" if path == "index.html"
          return "build diagnostics" if path.end_with?(".diagnostics.json")
          return "semantic XML of a member, whose presentation XML is rendered instead" if path.end_with?(".xml")
          return "replaced by the generated pages" if path.match?(PAGE) && path.start_with?("documents/")

          "not linked from any page and not in a carried folder"
        end
      end
    end
  end
end
