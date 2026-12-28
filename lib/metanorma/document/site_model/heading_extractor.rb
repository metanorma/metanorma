# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Assigns stable, route-unique ids to rendered h1/h2/h3 headings and
      # records the route's in-document table of contents on each entry's
      # Content. A fragment page (a clause/section rendered from the model
      # tree, without the document's `.main-section` wrapper) carries its own
      # heading as h1; document pages keep h1 as the page title and list
      # their h2/h3 headings. The slug and deduplication rules match the SPA
      # runtime's fallback so SPA and static sidebars link to the same
      # targets.
      class HeadingExtractor
        HEADING_TAG = /<(h[123])(\s[^>]*)?>(.*?)<\/\1>/mi
        MAIN_SECTION = /class\s*=\s*(["'])[^"']*\bmain-section\b/i
        ID_ATTRIBUTE = /\sid\s*=\s*(["'])(.*?)\1/i
        ANY_ID_ATTRIBUTE = /\sid\s*=\s*(["'])(.*?)\1/i
        RESERVED_IDS = %w[
          main-content site-sidebar site-topbar route-announcer skip-link
        ].freeze

        def initialize(entries)
          @entries = Array(entries)
        end

        def apply
          existing = existing_ids
          seen = Set.new
          @entries.each do |entry|
            content = entry.content
            next if content.nil? || content.html.to_s.empty?

            headings = []
            original = content.html.to_s
            fragment_page = !original.match?(MAIN_SECTION)
            html = original.gsub(HEADING_TAG) do |match|
              tag = Regexp.last_match(1)
              next match if tag.casecmp?("h1") && !fragment_page

              attrs = Regexp.last_match(2).to_s
              inner = Regexp.last_match(3)
              rewrite_heading(match, tag, attrs, inner, seen, headings,
                              existing)
            end
            entry.content = updated_content(content, html, headings)
          end
          @entries
        end

        private

        def existing_ids
          ids = Set.new(RESERVED_IDS)
          @entries.each do |entry|
            ids << entry.id.to_s unless entry.id.to_s.empty?
            ids << entry.anchor.to_s unless entry.anchor.to_s.empty?
            entry.content&.html.to_s.scan(ANY_ID_ATTRIBUTE) do |_quote, id|
              ids << id
            end
          end
          ids
        end

        def rewrite_heading(match, tag, attrs, inner, seen, headings, existing)
          text = heading_text(inner)
          return match if text.empty?

          id = attrs.match(ID_ATTRIBUTE)&.[](2)
          if id.to_s.empty?
            id = unique_id(heading_slug(text), existing, seen)
            existing << id
            attrs = "#{attrs} id=\"#{id}\""
          end
          unless seen.include?(id)
            seen << id
            headings << Heading.new(
              id: id,
              text: text,
              level: tag[1].to_i,
            )
          end
          "<#{tag}#{attrs}>#{inner}</#{tag}>"
        end

        def heading_text(inner)
          text = inner.to_s.gsub(/<[^>]*>/, "")
          text = text.gsub(/&nbsp;/i, " ")
          text = Metanorma::Utils.unescape_html(text)
          text.gsub(/[\s\u00a0]+/, " ").strip
        end

        def heading_slug(text)
          value = text.unicode_normalize(:nfd)
            .gsub(/[\u0300-\u036f]/, "")
            .downcase
            .gsub(/[^a-z0-9]+/, "-")
            .sub(/\A-/, "")
            .sub(/-\z/, "")
          value.empty? ? "section" : value
        end

        def unique_id(base, existing, seen)
          candidate = base
          suffix = 2
          while existing.include?(candidate) || seen.include?(candidate)
            candidate = "#{base}-#{suffix}"
            suffix += 1
          end
          candidate
        end

        def updated_content(content, html, headings)
          Content.new(
            media_type: content.media_type,
            html: html,
            text: content.text,
            source_ref: content.source_ref,
            diagnostics: content.diagnostics,
            headings: headings,
          )
        end
      end
    end
  end
end
