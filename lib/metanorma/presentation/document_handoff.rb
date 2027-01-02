# frozen_string_literal: true

module Metanorma
  module Presentation
    # Process-local handoff for the transformed presentation DOM.
    #
    # The presentation converter runs synchronously before the HTML leg of
    # a compile. Keeping the transformed DOM by presentation output path
    # lets the HTML converter hydrate the presentation model directly from
    # the DOM instead of re-reading and re-parsing the presentation XML it
    # just wrote. Entries are consumed on take and the compile driver
    # removes any that no consumer claimed.
    class DocumentHandoff
      @documents = {}
      @mutex = Mutex.new

      class << self
        def store(path, document)
          key = normalize(path)
          @mutex.synchronize { @documents[key] = document }
        end

        def take(path)
          key = normalize(path)
          @mutex.synchronize { @documents.delete(key) }
        end

        def delete(path)
          key = normalize(path)
          @mutex.synchronize { @documents.delete(key) }
        end

        private

        def normalize(path)
          File.expand_path(path.to_s)
        end
      end
    end
  end
end
