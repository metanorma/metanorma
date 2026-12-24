# frozen_string_literal: true

module Metanorma
  module Docx
    # Renders the index section (indexsect): its title as a top-level
    # heading (the style a clause's level-1 title takes), then its
    # mixed-content children routed through the walker.
    class IndexsectRenderer
      def initialize(resolver:, inline_renderer:, walker:)
        @resolver = resolver
        @inline_renderer = inline_renderer
        @walker = walker
      end

      def render(section, doc)
        render_title(section, doc)
        @walker.walk(section, doc)
      end

      private

      def render_title(section, doc)
        title = section_title(section)
        return unless title

        para = Uniword::Builder::ParagraphBuilder.new
        para.style = @resolver.heading_style(1)
        @inline_renderer.render_heading(title, para)
        doc << para
      end

      # The presentation XML titles the index with fmt-title; the
      # semantic <title> is the fallback.
      def section_title(section)
        %i[fmt_title title].each do |attr|
          next unless section.class.attributes.key?(attr)

          title = Array(section.public_send(attr)).first
          return title if title
        end
        nil
      end
    end
  end
end
