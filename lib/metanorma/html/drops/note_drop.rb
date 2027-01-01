# frozen_string_literal: true

module Metanorma
  module Html
    module Drops
      class NoteDrop < BlockElementDrop
        LABEL_CLASS = "note-label"
        private_constant :LABEL_CLASS

        def self.from_model(note, renderer:)
          id = renderer.safe_attr(note, :id)
          label = fmt_name_label(note, renderer) ||
            renderer.extract_block_label(note, "NOTE")

          content_parts = []
          label_rendered = label.nil?

          if note.content && !note.content.empty?
            content_parts << renderer.render_note_children(
              note, first_paragraph_label: label,
                    first_paragraph_label_class: LABEL_CLASS
            )
            label_rendered = true
          elsif Array(renderer.safe_attr(note, :semx)).empty?
            # A semx-wrapped body comes through render_note_children;
            # so do blocks. Only loose text is left to print here.
            inline = loose_text(note, renderer)
            unless inline.empty?
              if label_rendered
                content_parts << inline
              else
                content_parts << renderer.render_label_paragraph(inline,
                                                                 label: label,
                                                                 label_class: LABEL_CLASS)
                label_rendered = true
              end
            end
          end
          if Array(note.content).empty?
            content_parts << (renderer.render_note_children(note) || "")
          end

          if !label_rendered
            content_parts.unshift(renderer.render_label_paragraph("",
                                                                  label: label,
                                                                  label_class: LABEL_CLASS))
          end

          new(
            id: id,
            label_html: renderer.escape_html(label),
            content_html: content_parts.join,
            css_class: "note-block",
          )
        end

        # A flavor can relabel a note (the UN "Source" line under a
        # figure); the presentation XML carries that label in fmt-name.
        def self.fmt_name_label(note, renderer)
          fmt_name = renderer.safe_attr(note, :fmt_name)
          return nil unless fmt_name

          text = renderer.extract_plain_text(fmt_name).strip
          text.empty? ? nil : text
        end
        private_class_method :fmt_name_label

        def self.loose_text(note, renderer)
          texts = Array(note.element_order).select(&:text?)
            .map { |node| node.text_content.to_s }
          texts.all? { |text| text.strip.empty? } and return ""
          renderer.escape_html(texts.join)
        end
        private_class_method :loose_text
      end
    end
  end
end
