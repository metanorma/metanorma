# frozen_string_literal: true

module Metanorma
  module Html
    module Concerns
      # SVG logo loading and normalization mixed into BaseRenderer.
      # Logos ship as standalone SVG files; for inline embedding the xml
      # prolog and leading comments are stripped, a CSS class is added,
      # and width/height are normalized to the requested display height.
      #
      # The normalized SVG depends only on the resolved file, its mtime
      # and the requested height, so the result is cached per Context.
      module SvgProcessing
        LOGO_CACHE_KEY = :metanorma_html_logo_svgs

        def load_logo_svg(filename, height: 32)
          path = theme.resolve_logo_asset(filename)
          return nil unless File.exist?(path)

          cached_logo_svg(path, height)
        rescue StandardError
          nil
        end

        private

        def cached_logo_svg(path, height)
          mtime = File.mtime(path)
          context = Metanorma::Context.current
          cache = context.fetch(LOGO_CACHE_KEY) { {} }
          cached = cache[[path, height]]
          return cached[:svg] if cached && cached[:mtime] == mtime

          build_cached_logo_svg(context, cache, path, height, mtime)
        end

        def build_cached_logo_svg(context, cache, path, height, mtime)
          context.synchronize(LOGO_CACHE_KEY) do
            key = [path, height]
            cached = cache[key]
            next cached[:svg] if cached && cached[:mtime] == mtime

            svg = normalize_logo_svg(File.read(path), height)
            cache[key] = { mtime: mtime, svg: svg.freeze }
            svg
          end
        end

        def normalize_logo_svg(svg, height)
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
        end
      end
    end
  end
end
