# frozen_string_literal: true

require "digest"
require "etc"
require "fileutils"
require "json"

module Metanorma
  module Document
    # Opt-in persistent cache for stem MathML fragments. The conversion
    # (Plurimath parse + to_mathml + cleanup) depends only on the notation,
    # block flag, expression text and the parser gem versions, so a build
    # that repeats formulas or rebuilds a corpus can reuse the converted
    # fragment across processes without re-running Plurimath.
    #
    # The cache is enabled only through METANORMA_MATH_CACHE_DIR; without
    # it this module is a transparent pass-through and writes nothing.
    module StemMathCache
      ENV_KEY = "METANORMA_MATH_CACHE_DIR"
      JOBS_ENV_KEY = "METANORMA_MATH_CACHE_JOBS"
      FORMAT_VERSION = "1"
      PREFETCH_MIN_ENTRIES = 8
      MAX_DEFAULT_JOBS = 8

      module_function

      def cache_dir
        dir = ENV[ENV_KEY].to_s
        dir.empty? ? nil : dir
      end

      def fetch(key)
        dir = cache_dir
        return yield unless dir

        path = File.join(dir, filename(key))
        cached = read(path)
        return cached if cached

        value = yield
        write(path, value)
        value
      end

      # Fill cache misses for a document in parallel worker processes. The
      # Plurimath conversion runs in native parsing code that serializes
      # across Ruby threads/Ractors, so separate processes are what lets
      # the machine's cores share a cold build. Already cached keys are
      # skipped without forking; a build whose keys are all cached pays
      # only the filename checks.
      def prefetch(keys, jobs: cache_jobs, min_entries: PREFETCH_MIN_ENTRIES)
        dir = cache_dir
        return unless dir
        return unless Process.respond_to?(:fork)

        existing = begin
          Dir.children(dir)
        rescue SystemCallError
          []
        end
        existing_set = existing.each_with_object({}) { |name, set| set[name] = true }
        missing = keys.uniq.reject do |key|
          existing_set[filename(key)]
        end
        return if missing.size < min_entries || jobs <= 1

        pids = missing.each_slice((missing.size.to_f / jobs).ceil)
                  .filter_map do |slice|
          begin
            Process.fork do
              slice.each do |key|
                path = File.join(dir, filename(key))
                next if File.file?(path)

                value = begin
                  yield key
                rescue StandardError
                  nil
                end
                write(path, value) if value
              end
              exit! 0
            end
          rescue StandardError
            nil
          end
        end
        pids.each do |pid|
          Process.wait(pid)
        rescue StandardError
          nil
        end
      end

      def cache_jobs
        configured = Integer(ENV[JOBS_ENV_KEY].to_s, exception: false)
        return configured if configured&.positive?

        [[Etc.nprocessors, 1].max, MAX_DEFAULT_JOBS].min
      rescue StandardError
        1
      end

      def filename(key)
        payload = JSON.generate([FORMAT_VERSION, versions, *key])
        "#{Digest::SHA256.hexdigest(payload)}.mathml"
      end

      def versions
        %w[plurimath mml metanorma].map do |name|
          version = Gem.loaded_specs[name]&.version
          "#{name}:#{version || 'unknown'}"
        end.join(",")
      end

      def read(path)
        cached = File.binread(path)
        cached.empty? ? nil : cached.force_encoding(Encoding::UTF_8)
      rescue SystemCallError
        nil
      end

      def write(path, value)
        FileUtils.mkdir_p(File.dirname(path))
        temp = "#{path}.#{Process.pid}.#{rand(1 << 32)}.tmp"
        File.binwrite(temp, value)
        File.rename(temp, path)
      rescue SystemCallError
        File.delete(temp) if temp && File.exist?(temp)
      end
    end
  end
end
