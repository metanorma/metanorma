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
      end
    end
  end
end
