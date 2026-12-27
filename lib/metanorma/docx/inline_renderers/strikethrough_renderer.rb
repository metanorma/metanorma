# frozen_string_literal: true

module Metanorma
  module Docx
    module InlineRenderers
      # Renders <strike> as a strikethrough run.
      class StrikethroughRenderer
        include Base

        def render(element, para)
          text = parent.collect_text(element)
          return if text.nil? || text.empty?

          run = Uniword::Builder::RunBuilder.new
          run.text(text).strike
          para << run.build
        end
      end
    end
  end
end
