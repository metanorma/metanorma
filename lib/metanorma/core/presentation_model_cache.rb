# frozen_string_literal: true

require "digest"

module Metanorma
  module Core
    # Per-compile / per-collection cache of parsed presentation-XML document
    # models, keyed by the SHA-256 digest of the XML text and the model root
    # class it is parsed into.
    #
    # Each output leg that reads presentation XML into a typed model (HTML
    # conversion, DOCX conversion, collection site compilation) asks this
    # cache first, so the same XML is parsed into the same class at most once
    # per compile or collection (#2135). A cache instance is created inside
    # the Ractor doing the work and never crosses a Ractor boundary. The
    # active cache for a conversion is bound per thread (see {.with}): the
    # output legs of one compile run on a worker pool's threads, and two
    # compiles sharing a Ractor must not overwrite each other's scoped cache.
    #
    # The key includes the digest of the exact XML text being parsed, so a
    # changed presentation XML hashes to a new key and is parsed afresh
    # instead of being served from a stale entry.
    class PresentationModelCache
      CURRENT_KEY = :metanorma_presentation_model_cache

      def initialize
        @entries = {}
        @locks = {}
        @mutex = Mutex.new
        @hits = 0
        @misses = 0
      end

      # The model parsed from +xml+ as +model_class+. The block runs at most
      # once per (XML digest, model class) pair: threads racing on the same
      # pair wait on the key's lock and share the one parse's result.
      def fetch_model(xml, model_class, &)
        key = key_for(xml, model_class)
        found, value = lookup(key)
        return value if found

        lock_for(key).synchronize do
          found, value = lookup(key)
          return value if found

          store(key, &)
        end
      end

      # Drop every cached model while keeping the counters.
      def clear
        @mutex.synchronize do
          @entries.clear
          @locks.clear
        end
        self
      end

      def size
        @mutex.synchronize { @entries.size }
      end

      def stats
        @mutex.synchronize do
          { entries: @entries.size, hits: @hits, misses: @misses }
        end
      end

      def hits
        @mutex.synchronize { @hits }
      end

      def misses
        @mutex.synchronize { @misses }
      end

      # The cache bound to the current thread, or nil.
      def self.current
        Thread.current[CURRENT_KEY]
      end

      # Bind +cache+ to the current thread for the block's duration and
      # restore the previous binding afterwards.
      def self.with(cache)
        previous = current
        Thread.current[CURRENT_KEY] = cache
        yield cache
      ensure
        Thread.current[CURRENT_KEY] = previous
      end

      private

      def key_for(xml, model_class)
        xml = xml.to_s unless xml.is_a?(String)
        [Digest::SHA256.hexdigest(xml), model_class]
      end

      def store(key)
        model = yield
        @mutex.synchronize do
          @entries[key] = model
          @misses += 1
        end
        model
      end

      # [found, model]; a cache hit counts in +hits+, a miss is counted when
      # the parsed model is stored.
      def lookup(key)
        @mutex.synchronize do
          return [false, nil] unless @entries.key?(key)

          @hits += 1
          [true, @entries[key]]
        end
      end

      def lock_for(key)
        @mutex.synchronize { @locks[key] ||= Mutex.new }
      end
    end
  end
end
