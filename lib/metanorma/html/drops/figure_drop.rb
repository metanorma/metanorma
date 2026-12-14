# frozen_string_literal: true

module Metanorma
  module Html
    module Drops
      class FigureDrop < BlockElementDrop
        attr_reader :image_html, :caption_html, :key_html, :sub_figures_html

        def initialize(id: nil, image_html: nil, caption_html: nil, key_html: nil,
                       sub_figures_html: nil, css_class: nil)
          @id = id
          @image_html = image_html
          @caption_html = caption_html
          @key_html = key_html
          @sub_figures_html = sub_figures_html
          @css_class = css_class
        end

        def self.from_model(figure, renderer:)
          id = renderer.safe_attr(figure, :id)
          fig_name = renderer.safe_attr(figure,
                                        :fmt_name) || renderer.safe_attr(
                                          figure, :name
                                        )
          if id && fig_name
            renderer.register_figure_entry(id: id,
                                           text: renderer.extract_plain_text(fig_name))
          end

          image_html = if figure.image
                         renderer.render_image(figure.image)
                       elsif renderer.safe_attr(figure, :source)
                         src = renderer.safe_attr(figure, :source)
                         renderer.render_liquid("_image.html.liquid",
                                                "attrs" => %( src="#{renderer.escape_html(src)}"))
                       end
          image_html = [image_html, literal_html(figure, renderer),
                        body_html(figure, renderer)].compact.join

          caption_html = if fig_name || renderer.safe_attr(figure, :name)
                           el = renderer.safe_attr(figure,
                                                   :fmt_name) || figure.name
                           html = renderer.render_inline_element(el)
                           label = renderer.amend_figure_label(figure)
                           if label && !renderer.safe_attr(figure, :fmt_name)
                             html = "#{renderer.escape_html(label)}#{html}"
                           end
                           html
                         end

          sub_figures_parts = []
          figure.figure&.each do |sub|
            sub_figures_parts << (renderer.render_figure(sub) || "")
          end
          sub_figures_html = sub_figures_parts.join

          new(
            id: id,
            image_html: image_html,
            caption_html: caption_html,
            key_html: build_key_html(figure, renderer),
            sub_figures_html: sub_figures_html,
            css_class: "figure",
          )
        end

        class << self
          private

          # A figure may hold a preformatted block (ASCII art, computer
          # output) in place of an image.
          def literal_html(figure, renderer)
            pre = renderer.safe_attr(figure, :pre)
            return unless pre

            # The ISO model keeps the text in `text`, the base model in
            # `content`.
            text = renderer.safe_attr(pre, :text) ||
              renderer.safe_attr(pre, :content)
            id = %( id="#{renderer.escape_html(pre.id)}") if pre.id
            "<pre#{id}>#{renderer.escape_html(Array(text).join)}</pre>"
          end

          # A pseudocode figure holds paragraphs and source code in place
          # of an image.
          def body_html(figure, renderer)
            parts = Array(renderer.safe_attr(figure, :p)).map do |p|
              renderer.render_paragraph(p)
            end
            Array(renderer.safe_attr(figure, :sourcecode)).each do |sc|
              parts << renderer.render_sourcecode(sc)
            end
            html = parts.compact.join
            html.empty? ? nil : html
          end

          # Notes, plain definition lists, and figure.key (e.g.
          # <key class="formula_dl">) — symbol/footnote definitions
          # belonging to the figure.
          def build_key_html(figure, renderer)
            parts = []
            renderer.safe_attr(figure, :note)&.each do |n|
              parts << (renderer.render_note(n) || "")
            end
            renderer.safe_attr(figure, :dl)&.then do |dl|
              parts << (renderer.render_definition_list(dl) || "")
            end
            append_figure_key(parts, renderer.safe_attr(figure, :key), renderer)
            append_figure_footnotes(parts, figure, renderer)
            parts.join
          end

          # A <fn> placed directly in a figure has no inline marker to carry
          # it; show its text under the figure like a table footnote.
          def append_figure_footnotes(parts, figure, renderer)
            id = renderer.safe_attr(figure, :id)
            Array(renderer.safe_attr(figure, :footnotes)).each_with_index do |fn, i|
              body = renderer.fn_content_html(fn)
              next if body.to_s.empty?

              label = renderer.footnote_label_text(fn) || renderer.safe_attr(fn, :reference)
              parts << renderer.render_liquid(
                "_table_footnote.html.liquid",
                "target_id" => "#{id}-footnote-#{i + 1}",
                "label" => label.to_s, "content" => body
              )
            end
          end

          def append_figure_key(parts, key, renderer)
            parts << (renderer.render_key(key) || "") if key
          end
        end
      end
    end
  end
end
