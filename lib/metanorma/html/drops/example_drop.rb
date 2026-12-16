# frozen_string_literal: true

module Metanorma
  module Html
    module Drops
      class ExampleDrop < BlockElementDrop
        LABEL_CLASS = "example-label"
        private_constant :LABEL_CLASS

        def self.from_model(example, renderer:)
          id = renderer.safe_attr(example, :id)
          fmt_name = Array(renderer.safe_attr(example, :fmt_name)).first
          label_html = if fmt_name && math_in_name?(fmt_name)
                         renderer.render_inline_element(fmt_name).to_s
                       else
                         renderer.escape_html(
                           renderer.fmt_name_text(example) ||
                             renderer.extract_block_label(example, "EXAMPLE"),
                         )
                       end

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

        # Plain text would print math as its AsciiMath words, so only a
        # name that holds math is rendered as inline markup. isodoc wraps
        # the name's children in a semx inside fmt-name, so the math is
        # looked for in that semx (and any semx nested in it) as well.
        def self.math_in_name?(fmt_name)
          return true if Array(fmt_name.stem).any? || Array(fmt_name.fmt_stem).any?

          Array(fmt_name.semx).any? { |semx| math_in_semx?(semx) }
        end

        def self.math_in_semx?(semx)
          Array(semx.stem_child).any? || Array(semx.fmt_stem).any? ||
            Array(semx.math).any? ||
            Array(semx.semx).any? { |inner| math_in_semx?(inner) }
        end
        private_class_method :math_in_name?, :math_in_semx?
      end
    end
  end
end
