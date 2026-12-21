# frozen_string_literal: true

module Metanorma
  module Html
    module Drops
      class FormulaDrop < BlockElementDrop
        attr_reader :stem_html, :where_html, :where_label, :where_label_html,
                    :number_html

        def initialize(id: nil, stem_html: nil, where_html: nil, where_label: nil,
                       where_label_html: nil, number_html: nil, css_class: nil)
          @id = id
          @stem_html = stem_html
          @where_html = where_html
          @where_label = where_label
          @where_label_html = where_label_html
          @number_html = number_html
          @css_class = css_class
        end

        def self.from_model(formula, renderer:)
          id = renderer.safe_attr(formula, :id)

          stem_html = if formula.stem
                        renderer.render_stem_content(formula.stem)
                      end

          where_parts = []
          if formula.key
            if formula.key.dl
              where_parts << (renderer.render_definition_list(formula.key.dl) || "")
            end
            formula.key.p&.each do |para|
              where_parts << (renderer.render_paragraph(para) || "")
            end
          end
          formula.dl&.then do |dl|
            where_parts << (renderer.render_definition_list(dl) || "")
          end
          formula.p&.each do |para|
            next if renderer.safe_attr(para, :keep_with_next)

            where_parts << (renderer.render_paragraph(para) || "")
          end
          formula.note&.each do |note|
            where_parts << (renderer.render_note(note) || "")
          end
          where_html = where_parts.join

          needs_where_label = !formula.key.nil? || !formula.dl.nil? ||
            has_where_paragraph?(formula, renderer)
          where_label_html = where_label_html(formula, renderer)

          name_el = renderer.safe_attr(formula,
                                       :fmt_name) || renderer.safe_attr(
                                         formula, :name
                                       )
          number_html = if name_el
                          renderer.render_inline_element(name_el)
                        end

          new(
            id: id,
            stem_html: stem_html,
            where_html: where_html,
            where_label: needs_where_label,
            where_label_html: where_label_html,
            number_html: number_html,
            css_class: "formula",
          )
        end

        class << self
          private

          # Presentation XML writes the localized label ("where", in the
          # document language) as the formula's keep-with-next paragraph.
          def where_label_html(formula, renderer)
            para = Array(formula.p).find do |candidate|
              renderer.safe_attr(candidate, :keep_with_next)
            end
            return nil unless para

            html = renderer.render_mixed_inline(para).to_s.strip
            html.empty? ? nil : html
          end

          def has_where_paragraph?(formula, renderer)
            Array(formula.p).any? do |para|
              renderer.safe_attr(para, :keep_with_next)
            end
          end
        end
      end
    end
  end
end
