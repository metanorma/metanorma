# frozen_string_literal: true

module Metanorma
  module Document
    module Site
      # Allocates where each copied asset lives in the site, relative to the
      # site root. One source file always gets one destination, and two
      # different source files never share one:
      #   - ".." in a source path is written "_up" and a real folder name that
      #     starts with "_" gets one more "_", so the two cannot be confused;
      #   - if two different files still map to the same name (a relative and
      #     an absolute spelling, say), the later one goes under a numbered
      #     folder.
      # A destination never contains ".." so it cannot leave the site root.
      class AssetPaths
        def initialize
          @by_source = {}
          @taken = {}
        end

        # folder: the document's folder; resolved: the source file's absolute
        # path; spelled: the path as written in the document.
        def destination(folder, resolved, spelled)
          @by_source[[folder, resolved]] ||= allocate(folder, resolved, spelled)
        end

        private

        def allocate(folder, resolved, spelled)
          parts = spelled.split("/").reject { |part| part.empty? || part == "." }
            .map { |part| encode(part) }
          candidate = File.join(folder, "assets", *parts)
          number = 1
          while @taken.key?(candidate) && @taken[candidate] != resolved
            number += 1
            candidate = File.join(folder, "assets", number.to_s, *parts)
          end
          @taken[candidate] = resolved
          candidate
        end

        def encode(part)
          return "_up" if part == ".."

          part.start_with?("_") ? "_#{part}" : part
        end
      end
    end
  end
end
