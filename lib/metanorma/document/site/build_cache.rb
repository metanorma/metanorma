# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require_relative "../../collection/artifact_store"
require_relative "../../context"
require_relative "../../version"

module Metanorma
  module Document
    module Site
      # Persistent, content-addressed store for `to-site` build records.
      #
      # A site build is a function of its input closure: each member's
      # presentation XML, the collection-wide anchor index, the site
      # configuration and theme, the flavor and the engine version. A member's
      # index record and rendered page record are JSON documents named by that
      # closure's content hash. Entries are written atomically, verified on
      # read, and never trusted for an output file whose digest does not match:
      # a miss, a corrupt or stale entry is not an error, only a reason to
      # rebuild the member.
      class BuildCache
        FORMAT = 1
        DEFAULT_DIRNAME = ".metanorma-site-cache"

        attr_reader :dir

        def initialize(dir = DEFAULT_DIRNAME)
          @dir = dir.to_s
        end

        # The engine half of every closure: gem version and cache layout.
        def self.engine
          value = "#{Metanorma::VERSION}/#{FORMAT}"
          Metanorma::Context.current.fetch("metanorma_site_engine:#{value}") do
            value
          end
        end

        # Content address through the collection artefact store's hash, so both
        # caches mean the same thing by a content hash.
        def self.key(*inputs)
          Metanorma::Collection::ArtifactStore.content_hash(*inputs)
        end

        # Reads the record of +kind+ for member +key+ stored under the closure
        # +closure+. Returns nil unless the record exists, was written by this
        # cache format, and every field named in +match+ agrees.
        def read(kind, key, closure, match = {})
          return unless usable?

          data = load(path(kind, key, closure))
          return unless valid?(data, kind, key, closure, match)

          data
        end

        # Stores +data+ and drops superseded versions of the same member record.
        def write(kind, key, closure, data)
          return unless usable?

          payload = headers(kind, key, closure).merge(data)
          store(path(kind, key, closure), payload)
          prune(kind, key, closure)
          payload
        end

        # SHA-256 of a file's bytes, or nil when it is absent or unreadable.
        def self.file_digest(path)
          return unless File.file?(path)

          Digest::SHA256.hexdigest(File.binread(path))
        rescue SystemCallError
          nil
        end

        private

        def usable?
          !@dir.empty?
        end

        def headers(kind, key, closure)
          { "format" => FORMAT, "kind" => kind.to_s,
            "key" => key.to_s, "closure" => closure }
        end

        def valid?(data, kind, key, closure, match)
          data.is_a?(Hash) && headers_match?(data, kind, key, closure) &&
            match.all? { |name, value| data[name.to_s] == value }
        end

        def headers_match?(data, kind, key, closure)
          data["format"] == FORMAT && data["kind"] == kind.to_s &&
            data["key"] == key.to_s && data["closure"] == closure
        end

        def path(kind, key, closure)
          File.join(@dir, filename(kind, key, closure))
        end

        def filename(kind, key, closure)
          digest = Digest::SHA256.hexdigest(key.to_s)[0, 12]
          "#{slug(key)}.#{digest}.#{closure}.#{kind}.json"
        end

        def slug(key)
          key.to_s.gsub(/[^A-Za-z0-9._-]+/, "-")
            .gsub(/-{2,}/, "-").gsub(/\A-|-\z/, "")
        end

        def load(path)
          JSON.parse(File.read(path)) if File.file?(path)
        rescue JSON::ParserError, SystemCallError, EncodingError
          nil
        end

        def store(path, payload)
          FileUtils.mkdir_p(File.dirname(path))
          temp = "#{path}.#{Process.pid}.#{Thread.current.object_id}.tmp"
          File.write(temp, JSON.generate(payload))
          File.rename(temp, path)
        rescue SystemCallError, JSON::GeneratorError
          FileUtils.rm_f(temp) if temp
          nil
        end

        def prune(kind, key, closure)
          keep = path(kind, key, closure)
          pattern = File.join(@dir, filename(kind, key, "*"))
          glob = Dir.glob(pattern, File::FNM_DOTMATCH)
          glob.each { |file| File.delete(file) unless file == keep }
        rescue SystemCallError
          nil
        end
      end
    end
  end
end
