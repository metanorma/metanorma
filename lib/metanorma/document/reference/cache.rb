# frozen_string_literal: true

module Metanorma
  module Document
    module Reference
      # Per-Ractor validation cache. Entries are keyed by the resolved
      # path, file stat, validator and options; the stored value is a
      # ValidationResult without content, so caching validation state
      # never retains asset bytes. The store follows the per-Ractor
      # (Ruby 3.4+, Ractor.current[]) / per-Thread convention of the image
      # libraries, so a worker Ractor never shares an unshareable cache.
      class Cache
        def initialize
          @entries = {}
        end

        def fetch(key)
          @entries[key]
        end

        def write(key, value)
          @entries[key] = value
        end

        def clear
          @entries.clear
        end

        def size
          @entries.size
        end

        def values
          @entries.values
        end
      end

      module_function

      def store
        Ractor.current.respond_to?(:[]) ? Ractor.current : Thread.current
      end

      def default_cache
        store[:metanorma_reference_cache] ||= Cache.new
      end

      def clear_cache!
        default_cache.clear
      end
    end
  end
end
