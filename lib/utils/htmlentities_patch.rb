require "htmlentities"

module Metanorma
  module Utils
    # htmlentities constructs a fresh Encoder — with its encoding procs —
    # on every #encode call. Cleanup and smart-quote processing encode per
    # text node on document-scale compiles, so the rebuilds were a
    # measured hot spot. The Encoder is deterministic per (flavor,
    # instruction set) and stateless across encodes, so one encoder per
    # instruction set can be reused.
    #
    # The Ractor seal freezes the shared HTML_ENTITIES instance, so the
    # cache cannot live on the instance (nor can a worker write an ivar
    # on it). The main Ractor shares one cache under a lock; a non-main
    # Ractor keeps its own in a Thread-local slot.
    module HTMLEntitiesEncoderCache
      MAIN_CACHE_LOCK = Mutex.new

      def encode(source, *instructions)
        key = instructions.empty? ? [:basic] : instructions
        encoder =
          if Ractor.current == Ractor.main
            HTMLEntitiesEncoderCache.main_encoder(@flavor, key)
          else
            cache = (Thread.current[:metanorma_encoder_cache] ||= {})
            cache[[@flavor, key]] ||= ::HTMLEntities::Encoder.new(@flavor, key)
          end
        encoder.encode(source)
      end

      def self.main_encoder(flavor, key)
        MAIN_CACHE_LOCK.synchronize do
          cache = (@main_cache ||= {})
          cache[[flavor, key]] ||= ::HTMLEntities::Encoder.new(flavor, key)
        end
      end
    end

    ::HTMLEntities.prepend(HTMLEntitiesEncoderCache)
  end
end
