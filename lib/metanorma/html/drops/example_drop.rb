# frozen_string_literal: true

module Metanorma
  module Html
    module Drops
      class ExampleDrop < BlockElementDrop
        LABEL_CLASS = "example-label"
        private_constant :LABEL_CLASS

        def self.from_model(example, renderer:)
          id = renderer.safe_attr(example, :id)
          label_html = renderer.block_label_html(example, "EXAMPLE")

          collapsible = renderer.collapsible_examples?
          content_html = if collapsible
                           renderer.render_full_block_children(example) || ""
                         else
                           renderer.render_full_block_children(
                             example,
                             first_paragraph_label: label_html,
                             first_paragraph_label_class: LABEL_CLASS,
                           ) || ""
                         end

          new(
            id: id,
            label_html: label_html,
            content_html: content_html,
            css_class: "example",
            collapsible: collapsible,
          )
        end
      end
    end
  end
end
