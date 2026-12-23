# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Mixed-content walker. Extracts the traversal logic that the
      # Adapter used to hold as private methods (#walk_mixed_content,
      # #fallback_walk) into a standalone, injectable object.
      #
      # The walker is the bridge between the Adapter's dispatch entry
      # point and the renderers' recursion: a renderer that needs to
      # walk its children calls +@walker.walk(node, doc)+ rather than
      # recursing through the Adapter. This keeps renderers decoupled
      # from the Adapter and lets us swap dispatch strategies without
      # touching renderer code.
      class Walker
        include ModelUtils

        # +dispatcher+ must respond to +#call(node, doc)+ (e.g., a Method
        # or Proc) and is invoked for each non-text child encountered
        # during traversal.
        def initialize(dispatcher)
          @dispatcher = dispatcher
        end

        # Walk +node+'s children in document order. For each element
        # child, dispatch it via the configured dispatcher. Text
        # children are skipped (block-level walk, not inline).
        #
        # If +node+ has no element_order (i.e., not a Lutaml serializable
        # in ordered mode), falls back to attribute-based traversal.
        def walk(node, doc)
          return unless node
          return if title_node?(node)

          walked = false
          each_ordered_element(node) do |type, obj|
            walked = true
            next if type == :text

            @dispatcher.call(obj, doc)
          end
          return if walked

          fallback_walk(node, doc)
        end

        # Dispatch a single +node+ through the configured dispatcher.
        # Use when a renderer needs to send one specific child (e.g.,
        # a formula's +:dl+ or +:p+) through the normal dispatch path
        # rather than walking all of a node's children.
        def dispatch(node, doc)
          @dispatcher.call(node, doc)
        end

        # Walk every element in a collection-valued attribute (e.g.,
        # +formula.dl+, +formula.p+). No-op if the attribute is missing
        # or nil.
        def walk_attribute(node, attr, doc)
          return unless node.is_a?(Lutaml::Model::Serializable)
          return unless node.class.attributes.key?(attr)

          value = node.public_send(attr)
          return if value.nil?

          Array(value).each { |child| @dispatcher.call(child, doc) }
        end

        private

        # Titles are consumed by heading renderers. Walking them again
        # would emit their footnote paragraphs as stray body content.
        def title_node?(node)
          inline = Metanorma::Document::Components::Inline
          node.is_a?(inline::TitleWithAnnotationElement) ||
            node.is_a?(inline::FmtTitleElement) ||
            node.is_a?(inline::VariantTitleElement)
        end

        # Attribute-based fallback for nodes without element_order.
        # Visits any collection-valued attribute that holds block content.
        # Plain strings are skipped: some models (e.g. TextElement) carry
        # their text in an attribute of the same name.
        def fallback_walk(node, doc)
          return unless node.is_a?(Lutaml::Model::Serializable)

          BLOCK_ATTRS.each do |attr|
            next unless node.class.attributes.key?(attr)

            val = node.public_send(attr)
            next if val.nil?

            Array(val).each do |b|
              next if b.is_a?(String)

              @dispatcher.call(b, doc)
            end
          end
        end

        # `content` is the note body: NoteBlock maps <p> to :content
        # (Metanorma::Document::Components::Blocks::NoteBlock), and a
        # note nested inside a paragraph parses without element_order,
        # so the note body is only reachable through this fallback.
        BLOCK_ATTRS = %i[
          paragraphs tables figures formulas examples notes
          admonitions sourcecode_blocks quote_blocks
          definition_lists unordered_lists ordered_lists
          clause terms definitions references term
          p annex content ul ol dl formula quote semx table figure example
        ].freeze
        private_constant :BLOCK_ATTRS
      end
    end
  end
end
