# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Notes can carry their blocks directly or inside presentation semx.
      # Nested notes parsed in mixed paragraphs have no element_order.
      module NoteContent
        NOTE_BODY_ATTRS = %i[content p ul ol dl formula quote sourcecode
                             admonition semx table figure example
                             termexample].freeze
        NOTE_LABEL_ATTRS = %i[name fmt_name fmt_xref_label].freeze

        private

        def single_note_paragraph?(note)
          children = block_children(note)
          children.one? && plain_paragraph?(children.first)
        end

        # A quote is a paragraph subclass but keeps its own block style,
        # so it never takes the inline note label.
        # A presentation <semx> around blocks: the generic inline semx, or
        # the standoc term definition's own semx class.
        def semx_wrapper?(node)
          node.is_a?(Metanorma::Document::Components::Inline::SemxElement) ||
            node.is_a?(Metanorma::Standoc::Document::Terms::FmtDefinitionSemx)
        end

        def plain_paragraph?(node)
          components = Metanorma::Document::Components
          node.is_a?(components::Paragraphs::ParagraphBlock) &&
            !node.is_a?(components::MultiParagraph::QuoteBlock)
        end

        def block_children(node)
          children = if ordered?(node)
                       labels = NOTE_LABEL_ATTRS.flat_map do |attr|
                         Array(attribute_value(node, attr))
                       end
                       elements = []
                       each_ordered_element(node) do |type, child|
                         next unless type == :element
                         next if labels.any? { |label| label.equal?(child) }

                         elements << child
                       end
                       elements
                     else
                       NOTE_BODY_ATTRS.flat_map do |attr|
                         Array(attribute_value(node, attr))
                       end
                     end
          children.flat_map do |child|
            if semx_wrapper?(child)
              block_children(child)
            else
              child
            end
          end
        end
      end
    end
  end
end
