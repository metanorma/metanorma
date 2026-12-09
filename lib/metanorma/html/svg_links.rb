# frozen_string_literal: true

module Metanorma
  module Html
    # Re-points the hyperlinks of an inline SVG diagram for a multi-page site.
    # Only the hyperlink of an <a> element is a link; every other href
    # (<use>, <image>, gradients, filters, text paths) names a resource of the
    # SVG itself and is left exactly as written.
    # A link written as "#id" goes to the page that holds the id. A link that
    # an <svgmap> target replaces (its href names the SVG's own link; the
    # replacement is an xref, link or eref) goes where that replacement goes.
    # A link that resolves nowhere is dropped, so the shape stays inert
    # instead of pointing at a page that is not there. The SVG is an asset
    # string, so its attributes are rewritten in place.
    module SvgLinks
      ANCHOR = /<a(?=[\s>\/])[^>]*>/i
      HREF = /(?<name>(?:xlink:)?href)=(?<quote>["'])(?<value>[^"']*)\k<quote>/

      module_function

      # resolver answers #href_for(target) with a URL or nil; replacements is
      # {svg href => [target, kind]}.
      def call(svg, resolver, replacements = {})
        svg.gsub(ANCHOR) do |tag|
          tag.gsub(HREF) { rewrite(Regexp.last_match, resolver, replacements) }
        end
      end

      def rewrite(match, resolver, replacements)
        value = match[:value]
        target, kind = replacements.fetch(value) do
          [value.start_with?("#") ? value.delete_prefix("#") : nil, :xref]
        end
        return keep(match, value, resolver) if target.nil?
        return relative(match, target, resolver) if kind == :link && !hyperlink_id?(target)

        href = resolver.href_for(target.to_s, citation: kind == :eref)
        href ? attribute(match, href) : ""
      end

      # A link as written: dropped if its scheme is unsafe, else a relative
      # file link is counted and kept.
      def keep(match, value, resolver)
        return "" if unsafe_scheme?(value)

        resolver.source_link(value) if resolver.respond_to?(:source_link)
        match[0]
      end

      # A relative file link of a replacement: written as the author gave it.
      def relative(match, target, resolver)
        resolver.source_link(target) if resolver.respond_to?(:source_link)
        attribute(match, target)
      end

      def attribute(match, href)
        %(#{match[:name]}=#{match[:quote]}#{CGI.escapeHTML(href)}#{match[:quote]})
      end

      # A <link> replacement is a URL or a relative file; only a URL with a
      # scheme, or "#id", goes through the resolver.
      def hyperlink_id?(target)
        target.start_with?("#") || target.match?(/\A[a-z][a-z0-9+.-]*:/i)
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

      # [target, :eref | :xref | :link]
      def replacement_target(target)
        return [target.eref.bibitemid.to_s, :eref] if target.eref
        return [target.xref.target.to_s, :xref] if target.xref

        [target.link&.target.to_s, :link]
      end
    end
  end
end
