# frozen_string_literal: true

require "moxml"

module Metanorma
  module Document
    # Wraps a native Leptris XML document built outside Moxml's parser in
    # the Moxml facade. Moxml's parse path registers the engine's node
    # classes on the document before wrapping it; the presentation
    # transforms mutate through the facade (set_text_content and friends),
    # whose contract relies on that registration.
    class XMLDocument
      # Per-native document attachments that retain Moxml address
      # wrappers or related documents. On Ruby >= 4.1 Moxml's native
      # attachment store is a strong Hash keyed by object_id; a value
      # that references its own document or another one keeps both
      # alive for the process because the key's finalizer can never
      # run. Drop these once a converted DOM has been hydrated and no
      # longer needs wrappers.
      RELEASE_ATTACHMENTS = %i[
        address_natives declaration adopted_docs absorbed_sources
        absorbed_by children_source_docs entity_markers xpath_name_stale
        keep_entity_refs had_source_declaration
      ].freeze

      class << self
        def wrap(native, context = nil)
          context ||= Moxml::Context.new(:leptris)
          adapter = context.config.adapter
          if adapter.respond_to?(:register_mint_klasses!)
            adapter.register_mint_klasses!(native, hot: true)
          end
          if adapter.respond_to?(:set_entity_markers)
            adapter.set_entity_markers(native, false)
          end
          context.mark_namespaces_active! if
            context.respond_to?(:mark_namespaces_active!)
          Moxml::Wrappers::Document.new(native, context)
        end

        # Release the wrapper caches and adapter attachments that would
        # otherwise keep a consumed document (and its node wrappers)
        # alive through Moxml's strong attachment registry.
        def release(document)
          return if document.nil?

          native = native_document(document)
          context = document.respond_to?(:context) ? document.context : nil
          release_attachments(context&.config&.adapter, native)
          clear_wrapper_cache(native)
          context.release if context.respond_to?(:release)
        end

        private

        def native_document(document)
          native = document
          while native.respond_to?(:native) &&
              !native.is_a?(::Leptris::XML::Document)
            next_native = native.native
            break if next_native.equal?(native)

            native = next_native
          end
          native
        end

        def clear_wrapper_cache(native)
          return unless native.respond_to?(:wrapper_cache)

          cache = native.wrapper_cache
          cache.clear if cache.respond_to?(:clear)
        end

        def release_attachments(adapter, native)
          return unless native && adapter && adapter.respond_to?(:attachments)

          attachments = adapter.attachments
          RELEASE_ATTACHMENTS.each { |key| attachments.delete(native, key) }
        end
      end
    end
  end
end
