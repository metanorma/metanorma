# frozen_string_literal: true

require "cgi"
require_relative "../document/site/url_safety"

module Metanorma
  module Html
    # Re-points the hyperlinks of an inline SVG diagram for a multi-page site.
    # Only the hyperlink of an <a> element is a link; every other href
    # (<use>, <image>, gradients, filters, text paths) names a resource of the
    # SVG itself and is left exactly as written.
    # A link written as "#id" goes to the page that holds the id. A link that
    # an <svgmap> target replaces (its href names the SVG's own link; the
    # replacement is an xref, link or eref) goes where that replacement goes.
    # A link that resolves nowhere, or whose scheme a browser would run, is
    # dropped, so the shape stays inert. The SVG is an asset string, so its
    # tags are scanned in place: comments and CDATA are skipped, attribute
    # values may hold any quote or ">" inside the other quote, and an
    # attribute counts as a hyperlink when its local name is "href" (so
    # "xlink:href" and any other prefix for it, never "data-href").
    module SvgLinks
      Safety = Metanorma::Document::Site::UrlSafety
      ATTRIBUTE_VALUE = /"[^"]*"|'[^']*'|[^\s"'=<>`]+/
      ATTRIBUTE = /(?<space>\s+)(?<name>[^\s"'<>\/=]+)(?<eq>\s*=\s*)(?<value>#{ATTRIBUTE_VALUE})/
      TAG = /<(?<name>[A-Za-z_][^\s"'<>\/=]*)(?<attributes>(?:\s+[^\s"'<>\/=]+(?:\s*=\s*(?:#{ATTRIBUTE_VALUE}))?)*)\s*\/?>/
      SKIPPED = /<!--.*?-->|<!\[CDATA\[.*?\]\]>/m
      MARKUP = /#{SKIPPED}|#{TAG}/m
      # An svgmap keys the hotspots of its diagram ("1", "2", or a name such
      # as "unstructured_mesh") and replaces each with a target. A key no
      # target replaced is a hotspot the source never mapped: a bare token with
      # no path, extension, fragment or scheme. It leads nowhere, in this site
      # or the old one, so it is never taken for a file.
      UNMAPPED_HOTSPOT = %r{\A[^/.#?:\s]+\z}

      module_function

      # resolver answers #href_for(target) with a URL or nil; replacements is
      # {svg href => [target, kind]}.
      def call(svg, resolver, replacements = {})
        svg.gsub(MARKUP) do |markup|
          match = Regexp.last_match
          next markup unless match[:name] && anchor?(match[:name])

          markup.sub(match[:attributes]) do |attributes|
            attributes.gsub(ATTRIBUTE) { rewrite(Regexp.last_match, resolver, replacements) }
          end
        end
      end

      def anchor?(name)
        name.split(":").last == "a"
      end

      def rewrite(match, resolver, replacements)
        return match[0] unless match[:name].split(":").last == "href"

        value = Safety.decode(unquote(match[:value]))
        target, kind = replacements.fetch(value) do
          [value.start_with?("#") ? value.delete_prefix("#") : nil, :xref]
        end
        return keep(match, value, resolver) if target.nil?
        return "" if kind == :link && Safety.normalize(target).empty?
        return relative(match, target, resolver) if kind == :link && Safety.relative?(target) && !target.start_with?("#")
        return "" if kind == :link && !Safety.safe?(target)

        href = resolver.href_for(target.to_s.delete_prefix(kind == :link ? "#" : ""), citation: kind == :eref)
        href ? attribute(match, href) : ""
      end

      def unquote(value)
        value.length > 1 && %w[" '].include?(value[0]) && value[-1] == value[0] ? value[1..-2] : value
      end

      # Drop blank or unsafe URLs and unmapped hotspots (counted apart).
      # Count relative file links and keep them as written.
      def keep(match, value, resolver)
        return "" if Safety.normalize(value).empty?
        return "" unless Safety.safe?(value)
        return unmapped(value, resolver) if value.match?(UNMAPPED_HOTSPOT)

        return match[0] unless Safety.relative?(value)

        member = resolver.member_link(value) if resolver.respond_to?(:member_link)
        return (member.href ? attribute(match, member.href) : "") if member

        resolver.source_link(value) if resolver.respond_to?(:source_link)
        match[0]
      end

      def unmapped(value, resolver)
        resolver.unmapped_hotspot(value) if resolver.respond_to?(:unmapped_hotspot)
        ""
      end

      # A relative file link of a replacement: written as the author gave it.
      def relative(match, target, resolver)
        member = resolver.member_link(target) if resolver.respond_to?(:member_link)
        return (member.href ? attribute(match, member.href) : "") if member

        resolver.source_link(target) if resolver.respond_to?(:source_link)
        attribute(match, target)
      end

      def attribute(match, href)
        "#{match[:space]}#{match[:name]}#{match[:eq]}\"#{CGI.escapeHTML(href)}\""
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
