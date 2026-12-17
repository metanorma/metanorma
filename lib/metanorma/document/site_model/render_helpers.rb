# frozen_string_literal: true

require "cgi"
require "digest"

module Metanorma
  module Document
    class SiteModel
      # Shared deterministic rendering helpers for the site serializers.
      module RenderHelpers
        MEDIA_TYPES = {
          ".html" => "text/html",
          ".htm" => "text/html",
          ".js" => "text/javascript",
          ".mjs" => "text/javascript",
          ".css" => "text/css",
          ".json" => "application/json",
          ".svg" => "image/svg+xml",
          ".png" => "image/png",
          ".jpg" => "image/jpeg",
          ".jpeg" => "image/jpeg",
          ".gif" => "image/gif",
          ".webp" => "image/webp",
          ".woff2" => "font/woff2",
          ".woff" => "font/woff",
          ".ttf" => "font/ttf",
          ".xml" => "application/xml",
          ".txt" => "text/plain",
        }.freeze

        module_function

        def escape(text)
          CGI.escapeHTML(text.to_s)
        end

        def checksum(content)
          Digest::SHA256.hexdigest(content.to_s)
        end

        def media_type_for(path)
          extension = File.extname(path.to_s).downcase
          MEDIA_TYPES.fetch(extension, "application/octet-stream")
        end

        def asset_kind(path, media_type)
          case media_type
          when "text/javascript" then "script"
          when "text/css" then "stylesheet"
          when "application/json" then "data"
          when /^image\// then "image"
          when /^font\// then "font"
          else
            extension = File.extname(path.to_s).downcase
            extension.empty? ? "file" : extension.delete_prefix(".")
          end
        end

        def absolute_url(base_url, path, base_path: nil)
          base = base_url.to_s
          value = path.to_s
          return value if base.empty?

          value = strip_base_path(value, base, base_path) unless base_path.to_s.empty?
          base = base.sub(%r{/+\z}, "")
          return base if value.empty?
          return "#{base}#{value}" if value.start_with?("/")

          "#{base}/#{value}"
        end

        def strip_base_path(value, base, base_path)
          base_uri_path = base.sub(%r{\A[a-z][a-z0-9+.-]*://[^/]*}i, "")
          return value unless base_uri_path == base_path ||
            base_uri_path.end_with?(base_path)
          return value unless value == base_path ||
            value.start_with?("#{base_path}/")

          stripped = value.delete_prefix(base_path)
          stripped.empty? ? "/" : stripped
        end

        def sitemap_xml(model)
          entries = model.sitemap&.entries || []
          lines = [
            '<?xml version="1.0" encoding="UTF-8"?>',
            '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" ' \
            'xmlns:xhtml="http://www.w3.org/1999/xhtml">',
          ]
          entries.each do |entry|
            lines << "  <url>"
            lines << "    <loc>#{escape(entry.url || entry.path)}</loc>"
            Array(entry.alternates).each do |alternate|
              href = alternate.href || alternate.path
              lines << "    <xhtml:link rel=\"alternate\" " \
                       "hreflang=\"#{escape(alternate.hreflang)}\" " \
                       "href=\"#{escape(href)}\"/>"
            end
            lines << "  </url>"
          end
          lines << "</urlset>"
          "#{lines.join("\n")}\n"
        end

        def robots_txt(model)
          robots = model.robots
          return "User-agent: *\nAllow: /\n" if robots.nil?

          lines = ["User-agent: #{robots.user_agent || '*'}", ""]
          Array(robots.allow).each { |path| lines << "Allow: #{path}" }
          Array(robots.disallow).each { |path| lines << "Disallow: #{path}" }
          if robots.sitemap_url.to_s != ""
            lines << "Sitemap: #{robots.sitemap_url}"
          end
          "#{lines.join("\n")}\n"
        end

        def file(path, content, media_type = nil)
          EmittedFile.new(
            path: path,
            media_type: media_type || media_type_for(path),
            content: content.to_s,
            checksum: checksum(content),
          )
        end
      end
    end
  end
end
