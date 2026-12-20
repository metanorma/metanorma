# frozen_string_literal: true

require "fileutils"

module Metanorma
  module Document
    module Site
      # The only way the builder writes a file. Every destination is checked
      # against the real output folder: it must lie inside it once symlinks
      # are followed (in its folders and as the file itself), so an existing
      # link in the output folder can never send a write somewhere else.
      class OutputWriter
        class UnsafeOutput < StandardError; end

        def initialize(root)
          FileUtils.mkdir_p(root)
          @root = File.realpath(root)
        end

        def write(relative, content)
          File.write(prepare(relative), content)
        end

        def copy(from, relative)
          FileUtils.cp(from, prepare(relative))
        end

        private

        def prepare(relative)
          target = File.expand_path(relative, @root)
          refuse(relative) unless target.start_with?("#{@root}#{File::SEPARATOR}")
          existing = File.dirname(target)
          existing = File.dirname(existing) until File.exist?(existing) || File.symlink?(existing)
          confirm_inside(existing, relative)
          FileUtils.mkdir_p(File.dirname(target))
          confirm_inside(File.dirname(target), relative)
          refuse(relative) if File.symlink?(target)
          target
        end

        def confirm_inside(path, relative)
          real = File.realpath(path)
          return if real == @root || real.start_with?("#{@root}#{File::SEPARATOR}")

          refuse(relative)
        rescue Errno::ENOENT, Errno::ELOOP
          refuse(relative)
        end

        def refuse(relative)
          raise UnsafeOutput, "refusing to write outside the output folder: #{relative}"
        end
      end
    end
  end
end
