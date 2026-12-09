# frozen_string_literal: true

module Metanorma
  module Html
    # Re-points the hyperlinks of an inline SVG diagram for a multi-page site.
    # A link written as "#id" goes to the page that holds the id. A link that
    # an <svgmap> target replaces (its href names the SVG's own link; the
    # replacement is an xref, link or eref) goes where that replacement goes.
    # A link that resolves nowhere is dropped, so the shape stays inert
    # instead of pointing at a page that is not there. The SVG is an asset
    # string, so its attributes are rewritten in place.
    module SvgLinks
      HREF = /(?<name>(?:xlink:)?href)=(?<quote>["'])(?<value>[^"']*)\k<quote>/

      module_function

      # resolver answers #href_for(target) with a URL or nil; replacements is
      # {svg href => target}.
      def call(svg, resolver, replacements = {})
        svg.gsub(HREF) do
          match = Regexp.last_match
          value = match[:value]
          target, citation = replacements.fetch(value) do
            [value.start_with?("#") ? value.delete_prefix("#") : nil, false]
          end
          if target.nil?
            next "" if unsafe_scheme?(value)

            resolver.source_link(value) if resolver.respond_to?(:source_link)
            next match[0]
          end

          href = resolver.href_for(target.to_s, citation: citation)
          href ? %(#{match[:name]}=#{match[:quote]}#{CGI.escapeHTML(href)}#{match[:quote]}) : ""
        end
      end

      # "javascript:", "data:" and the like never stay in a diagram link.
      def unsafe_scheme?(value)
        scheme = value[/\A([a-z][a-z0-9+.-]*):/i, 1]
        !scheme.nil? && !%w[http https mailto].include?(scheme.downcase)
      end

      # The svgmap's replacements, by the SVG href they overwrite.
      def replacements(svgmap)
        Array(svgmap&.target).to_h do |t|
          [t.href.to_s, replacement_target(t)]
        end
      end

      # [target, written for a bibliography entry?]
      def replacement_target(target)
        return [target.eref.bibitemid.to_s, true] if target.eref

        [(target.xref&.target || target.link&.target).to_s, false]
      end
    end
  end
end
