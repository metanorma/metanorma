# frozen_string_literal: true

module Metanorma
  module Docx
    # Renders the preface: foreword, introduction, and preface clauses.
    #
    # Era C layout:
    #   - Foreword title with `foreword` paragraph style, wrapped in
    #     Context#with_foreword so child paragraphs pick up the zone
    #   - Introduction title with `introduction` style, wrapped in
    #     Context#with_introduction
    #   - Preface clauses routed through the dispatcher; clauses whose
    #     type is "toc" are skipped (TocBuilder owns them)
    #
    # Extracted from Adapter so Adapter stays a thin orchestrator.
    class PrefaceRenderer
      include Renderers::Base

      TOC_CLAUSE_TYPE = "toc"
      private_constant :TOC_CLAUSE_TYPE

      def initialize(resolver:, context:, inline_renderer:, walker:)
        @resolver = resolver
        @context = context
        @inline_renderer = inline_renderer
        @walker = walker
      end

      # Preface children in the order the source gives them. A flavor
      # preface maps <clause> to :clause or (standoc) :content.
      CHILD_ATTRS = %i[abstract foreword introduction acknowledgements
                       executivesummary clause content].freeze
      private_constant :CHILD_ATTRS

      # Preface sections drawn as a titled section in the foreword
      # title style, like the abstract.
      TITLED_ATTRS = %i[abstract acknowledgements executivesummary].freeze
      private_constant :TITLED_ATTRS

      CLAUSE_ATTRS = %i[clause content].freeze
      private_constant :CLAUSE_ATTRS

      def render(preface, doc)
        entries = ordered_children(preface)
        last_foreword = entries.rindex { |attr, _| attr == :foreword }

        entries.each_with_index do |(attr, child), idx|
          render_child(attr, child, doc,
                       idx == last_foreword && content_after?(entries, idx))
        end
      end

      private

      # A preface clause goes through the dispatcher, so the registered
      # clause renderer draws its heading at clause depth.
      def render_child(attr, child, doc, page_break)
        case attr
        when *TITLED_ATTRS then render_titled_section(child, doc, :foreword)
        when :foreword then render_foreword(child, doc, page_break)
        when :introduction
          @context.with_introduction do
            render_titled_section(child, doc, :introduction)
          end
        when *CLAUSE_ATTRS then @walker.dispatch(child, doc)
        end
      end

      # The foreword zone wraps the title and body; the page break after
      # the last foreword is drawn only when something renders after it.
      def render_foreword(foreword, doc, page_break)
        @context.with_foreword do
          render_titled_section(foreword, doc, :foreword)
          doc.page_break if page_break
        end
      end

      def content_after?(entries, idx)
        entries[(idx + 1)..].any?
      end

      # [attr, child] pairs in source order, TOC clauses dropped. Walks
      # element_order, each element name resolved to its attribute
      # through the preface's XML mapping, so a clause is drawn once
      # whatever attribute the flavor maps it to; children the order
      # record does not cover follow in declaration order.
      def ordered_children(preface)
        queues = CHILD_ATTRS.to_h do |attr|
          [attr, attribute_collection(preface, attr).compact.dup]
        end

        entries = []
        element_names = build_element_mapping(preface) || {}
        order = preface.element_order if preface.respond_to?(:element_order)
        Array(order).each do |el|
          next unless el.respond_to?(:element?) && el.element?

          attr = element_names[el.name]&.to_sym
          queue = queues[attr]
          entries << [attr, queue.shift] if queue && !queue.empty?
        end
        queues.each do |attr, queue|
          queue.each do |child|
            entries << [attr, child]
          end
        end

        entries.reject do |attr, child|
          CLAUSE_ATTRS.include?(attr) && toc_clause?(child)
        end
      end

      def render_titled_section(section, doc, style_key)
        title = section.fmt_title || section.title
        if title
          para = Uniword::Builder::ParagraphBuilder.new
          para.style = @resolver.paragraph_style(style_key)
          with_bookmark(section, para) do
            @inline_renderer.render(title, para)
          end
          doc << para
        end
        @walker.walk(section, doc)
      end

      def toc_clause?(clause)
        return false unless clause.class.attributes.key?(:type)

        clause.type == TOC_CLAUSE_TYPE
      end
    end
  end
end
