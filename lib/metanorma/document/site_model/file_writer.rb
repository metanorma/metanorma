# frozen_string_literal: true

require "fileutils"

module Metanorma
  module Document
    class SiteModel
      # Writes emitted files below an explicit consumer destination. Path
      # containment is enforced: emitted paths are relative and may never
      # escape the destination directory.
      module FileWriter
        module_function

        def write(files, destination)
          root = File.expand_path(destination.to_s)
          Array(files).each do |file|
            relative = file.path.to_s
            raise ArgumentError, "unsafe emitted path #{relative.inspect}" unless safe?(relative)

            target = File.expand_path(relative, root)
            unless target == root || target.start_with?("#{root}#{File::SEPARATOR}")
              raise ArgumentError, "path escapes destination: #{relative.inspect}"
            end

            FileUtils.mkdir_p(File.dirname(target))
            File.binwrite(target, file.content.to_s)
          end
          root
        end

        def safe?(path)
          value = path.to_s
          return false if value.empty?
          return false if value.start_with?("/") || value.include?("\\")
          return false if value.include?("\x00")

          segments = value.split("/")
          return false if segments.any?(&:empty?)

          !segments.intersect?([".", ".."])
        end
      end
    end
  end
end
