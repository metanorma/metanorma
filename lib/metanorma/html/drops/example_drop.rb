# frozen_string_literal: true

module Metanorma
  module Html
    module Drops
      class ExampleDrop < BlockElementDrop
        LABEL_CLASS = "example-label"
        private_constant :LABEL_CLASS

        def self.from_model(example, renderer:)
          id = renderer.safe_attr(example, :id)
          label = renderer.fmt_name_text(example) ||
            renderer.extract_block_label(example, "EXAMPLE")

          content_html = renderer.render_full_block_children(
            example,
            first_paragraph_label: renderer.escape_html(label),
            first_paragraph_label_class: LABEL_CLASS,
          ) || ""

          new(
            id: id,
            label_html: renderer.escape_html(label),
            content_html: content_html,
            css_class: "example",
          )
        end
      end
    end
  end
end
