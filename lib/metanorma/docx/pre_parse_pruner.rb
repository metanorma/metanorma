# frozen_string_literal: true

module Metanorma
  module Docx
    # Removes presentation metadata the adapter never reads from the root.
    module PreParsePruner
      ROOT_ONLY = %w[
        metanorma-extension
        localized-strings
        fmt-footnote-container
        termdocsource
      ].freeze
      # metanorma-extension: presentation configuration and CSS for other
      # outputs.
      # localized-strings: labels have already been inserted in the rendered
      # nodes.
      # fmt-footnote-container: DOCX emits footnotes from inline fn elements.
      # termdocsource: document-level source declarations belong to the semantic
      # model.
      # Keep these names below the root. In particular, formulas consume
      # their own fmt-footnote-container.

      # Removes root-level presentation metadata from +root+ (the
      # document root element, or a collection member root).
      def self.prune(root)
        return unless root

        namespace = root.namespace&.href
        root.element_children.each do |child|
          next unless child.namespace&.href == namespace

          child.remove if ROOT_ONLY.include?(child.name)
        end
      end
    end
  end
end
