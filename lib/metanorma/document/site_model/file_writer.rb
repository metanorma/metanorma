# frozen_string_literal: true

require "fileutils"
require "securerandom"

module Metanorma
  module Document
    class SiteModel
      # Writes emitted files below an explicit consumer destination. Path
      # containment is enforced: emitted paths are relative and may never
      # escape the destination directory.
      module FileWriter
        module_function

        # Write a stream of emitted files below the destination. The stream
        # is iterated once, lazily: an Enumerator (static serializer
        # streaming write) is consumed one file at a time rather than
        # materialized; arrays keep working as before.
        def write(files, destination)
          root = File.expand_path(destination.to_s)
          return root if files.nil?

          files.each { |file| write_file(file, root) }
          root
        end

        # write one emitted file below an already-expanded destination root;
        # returns the written file path
        def write_file(file, root)
          relative = file.path.to_s
          raise ArgumentError, "unsafe emitted path #{relative.inspect}" unless safe?(relative)

          target = File.expand_path(relative, root)
          unless target == root || target.start_with?("#{root}#{File::SEPARATOR}")
            raise ArgumentError, "path escapes destination: #{relative.inspect}"
          end

          FileUtils.mkdir_p(File.dirname(target))
          atomic_write(target, file.content.to_s)
          target
        end

        # Write to a unique temporary file in the target directory and
        # rename it over the destination: readers and concurrent shards see
        # either the old or the complete new bytes, never a partial file.
        def atomic_write(target, content)
          directory = File.dirname(target)
          temp = File.join(
            directory,
            ".#{File.basename(target)}.#{Process.pid}." \
            "#{SecureRandom.hex(8)}.tmp",
          )
          begin
            File.binwrite(temp, content)
            File.rename(temp, target)
          rescue StandardError
            File.delete(temp) if File.exist?(temp)
            raise
          end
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
