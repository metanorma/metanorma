# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      module TableCellElement
        # Shared infrastructure for per-element-type table cell handlers.
        #
        # A TableCellElement handler renders one kind of model element
        # (paragraph, note, ordered list, etc.) into a CellTarget. All
        # handlers receive the resolver and inline_renderer at
        # construction. A handler whose element can hold further block
        # content also gets the +dispatcher+, a callable taking
        # (element, target) that renders any cell element, nested
        # tables included.
        #
        # Subclasses MUST implement +render(element, target)+.
        module Base
          attr_reader :resolver, :inline_renderer, :dispatcher

          def initialize(resolver:, inline_renderer:, dispatcher: nil)
            @resolver = resolver
            @inline_renderer = inline_renderer
            @dispatcher = dispatcher
          end

          # The paragraph styleId the target asks for, or nil.
          def target_style(target)
            @resolver.paragraph_style(target.style_key) if target.style_key
          end
        end
      end
    end
  end
end
