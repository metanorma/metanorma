# frozen_string_literal: true

module Metanorma
  module Docx
    # Renders the <boilerplate> statements (copyright, license, legal,
    # feedback and plain clauses) in source order, ahead of the table
    # of contents.
    #
    # Statement and clause titles use the boilerplate_title style, not a
    # HeadingN style: the basic style has no outline level, as the
    # boilerplate is not part of the document outline, so a TOC refresh
    # in Word leaves it out. Paragraphs,
    # quotes and other blocks go through the dispatcher as anywhere
    # else in the body.
    class BoilerplateRenderer
      include Renderers::Base

      def render(boilerplate, doc)
        render_children(boilerplate, doc)
      end

      private

      def render_children(node, doc)
        children(node).each do |child|
          next if title?(child)

          if section?(child)
            render_section(child, doc)
          else
            @walker.dispatch(child, doc)
          end
        end
      end

      # Element children in document order; a node without element
      # order falls back to its attributes in declaration order.
      def children(node)
        ordered = []
        each_ordered_element(node) do |type, obj|
          ordered << obj if type == :element
        end
        return ordered if ordered?(node)

        node.class.attributes.keys
          .flat_map { |attr| attribute_collection(node, attr) }
          .grep(Lutaml::Model::Serializable)
      end

      def render_section(section, doc)
        render_title(section, doc)
        render_children(section, doc)
      end

      def render_title(section, doc)
        title = attribute_value(section, :fmt_title) ||
          attribute_value(section, :title)
        return unless title

        para = Uniword::Builder::ParagraphBuilder.new
        style = @resolver.paragraph_style(:boilerplate_title)
        para.style = style if style
        with_bookmark(section, para) do
          @inline_renderer.render_heading(title, para)
        end
        doc << para
      end

      def section?(node)
        node.is_a?(Metanorma::Standoc::Document::Sections::ContentSection)
      end

      def title?(node)
        inline = Metanorma::Document::Components::Inline
        node.is_a?(inline::TitleWithAnnotationElement) ||
          node.is_a?(inline::FmtTitleElement) ||
          node.is_a?(inline::VariantTitleElement) ||
          node.is_a?(inline::FmtXrefLabelElement)
      end
    end
  end
end
