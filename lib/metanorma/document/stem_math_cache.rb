# frozen_string_literal: true

require "digest"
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
      FORMAT_VERSION = "1"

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

      def filename(key)
        notation, block, text = key
        payload = JSON.generate([FORMAT_VERSION, versions, notation, block, text])
        "#{Digest::SHA256.hexdigest(payload)}.mathml"
      end

      def versions
        %w[plurimath mml metanorma].map do |name|
          version = Gem.loaded_specs[name]&.version
          "#{name}:#{version || 'unknown'}"
        end.join(",")
      end

      def read(path)
        return unless File.file?(path)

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
