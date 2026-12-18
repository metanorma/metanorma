# frozen_string_literal: true

module Metanorma
  module Html
    module Concerns
      # SVG logo loading and normalization mixed into BaseRenderer.
      # Logos ship as standalone SVG files; for inline embedding the xml
      # prolog and leading comments are stripped, a CSS class is added,
      # and width/height are normalized to the requested display height.
      module SvgProcessing
        def load_logo_svg(filename, height: 32)
          path = theme.resolve_logo_asset(filename)
          return nil unless File.exist?(path)

          svg = File.read(path)
          svg = svg.sub(/\A<\?xml[^?]*\?>\s*/, "")
          svg = svg.sub(/\A\s*<!--.*?-->\s*/m, "")
          svg = svg.sub(/<svg\s/, '<svg class="header-logo" ')
          svg = if svg.match?(/<svg[^>]*\sheight="[^"]*"/)
                  svg.sub(/(<svg[^>]*?)(\sheight="[^"]*")/,
                          "\\1 height=\"#{height}\"")
                else
                  svg.sub(/(<svg\b)/, "\\1 height=\"#{height}\"")
                end
          # Scoped to the opening tag so the quantifier cannot nest and
          # blow up polynomially on hostile input (CodeQL poly-regex).
          # The root id is dropped: the same mark rendered in more than
          # one slot (header and cover) must not repeat an HTML id.
          svg.sub(/<svg\b[^>]*/) do |tag|
            tag.sub(/\swidth="[^"]*"/, "").sub(/\sid="[^"]*"/, "")
          end
        rescue StandardError
          nil
        end
      end
    end
  end
end
