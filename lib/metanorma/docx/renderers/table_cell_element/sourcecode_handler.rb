# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      module TableCellElement
        # Renders a <sourcecode> inside a table cell through the body
        # SourcecodeRenderer, so the block prints once from its formatted
        # child. The paragraph handler would walk both the raw body and
        # the formatted child and print the code twice.
        class SourcecodeHandler
          include Base

          def initialize(resolver:, inline_renderer:, dispatcher:)
            super(resolver: resolver, inline_renderer: inline_renderer)
            @dispatcher = dispatcher
          end

          def render(element, target)
            renderer.render(element, target)
          end

          private

          def renderer
            @renderer ||= SourcecodeRenderer.new(
              @resolver, @inline_renderer, block_dispatcher: @dispatcher
            )
          end
        end
      end
    end
  end
end
