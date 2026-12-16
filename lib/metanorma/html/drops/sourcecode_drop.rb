# frozen_string_literal: true

module Metanorma
  module Html
    module Drops
      class SourcecodeDrop < BlockElementDrop
        attr_reader :lang, :name_html, :code_html, :annotations_html

        def initialize(id: nil, lang: nil, name_html: nil, code_html: nil,
css_class: nil, annotations_html: nil)
          @id = id
          @lang = lang
          @name_html = name_html
          @code_html = code_html
          @css_class = css_class
          @annotations_html = annotations_html
        end

        def self.from_model(sc, renderer:)
          id = renderer.safe_attr(sc, :id)
          lang = renderer.safe_attr(sc, :lang)

          name_html = if renderer.safe_attr(sc, :fmt_name) || sc.name
                        renderer.render_inline_element(
                          renderer.safe_attr(sc, :fmt_name) || sc.name,
                        )
                      end

          code_text = if sc.body
                        sc.body.decoded_content
                      elsif sc.content
                        Array(sc.content).join
                      else
                        ""
                      end

          raw_body = Array(sc.body&.content).join
          fmt = renderer.safe_attr(sc, :fmt_sourcecode)
          code_html = if fmt && Array(fmt.span).any? &&
            fmt_text(fmt).gsub(/\s+/, "") == code_text.gsub(/\s+/, "")
                        render_fmt_sourcecode(fmt, renderer)
                      elsif raw_body.match?(EMBEDDED_INLINE_TAG)
                        renderer.render_code_body_html(raw_body, lang: lang)
                      else
                        XmlHighlighter.highlight(code_text, lang: lang)
                      end

          new(
            id: id,
            lang: lang,
            name_html: name_html,
            code_html: code_html,
            css_class: "sourcecode",
            annotations_html: annotations_key_html(sc, renderer),
          )
        end

        # Real element tags in the body's raw (markup-encoded) content:
        # hyperlinked listings carry semx/xref/bookmark elements among
        # the code. Code angle brackets are entities in this form, so a
        # literal tag here is always a document element.
        EMBEDDED_INLINE_TAG = %r{<(semx|bookmark|xref|fmt-xref)\b}

        # The presentation pipeline preserves Rouge token markup in
        # <fmt-sourcecode>: spans carry the original Rouge classes the
        # source-highlighter CSS targets, and mixed text carries the
        # original whitespace/line breaks. Render it in document order,
        # keeping callouts as the literal <n> marker.
        def self.fmt_text(fmt)
          fmt.each_mixed_content.map do |child|
            case child
            when String
              child
            when Metanorma::Document::Components::Inline::SpanElement
              span_text(child)
            when Metanorma::Document::Components::Lists::DefinitionList
              ""
            else
              ""
            end
          end.join
        end

        def self.span_text(span)
          span.each_mixed_content.map do |child|
            case child
            when String
              child
            when Metanorma::Document::Components::ReferenceElements::Callout
              "<#{Array(child.text).join}>"
            when Metanorma::Document::Components::Inline::SpanElement
              span_text(child)
            else
              ""
            end
          end.join
        end

        def self.render_fmt_sourcecode(fmt, renderer)
          parts = []
          fmt.each_mixed_content do |child|
            case child
            when String
              parts << renderer.escape_html(child)
            when Metanorma::Document::Components::Inline::SpanElement
              parts << render_source_span(child, renderer)
            when Metanorma::Document::Components::Lists::DefinitionList
              next
            else
              parts << renderer.render_inline_element(child).to_s
            end
          end
          parts.join
        end

        def self.render_source_span(span, renderer)
          inner = span.each_mixed_content.map do |child|
            case child
            when String
              renderer.escape_html(child)
            when Metanorma::Document::Components::ReferenceElements::Callout
              text = Array(child.text).join
              "&lt;#{renderer.escape_html(text)}&gt;"
            when Metanorma::Document::Components::Inline::SpanElement
              render_source_span(child, renderer)
            else
              renderer.render_inline_element(child).to_s
            end
          end.join
          klass = renderer.escape_html(span.class_attr.to_s)
          klass.empty? ? inner : %(<span class="#{klass}">#{inner}</span>)
        end

        # Callout annotations render as a Key definition list under the
        # code, like the native isodoc figdl block. Callouts are numbered
        # in document order.
        def self.annotations_key_html(sc, renderer)
          annotations = Array(renderer.safe_attr(sc, :callout_annotations))
          return nil if annotations.empty?

          rows = annotations.each_with_index.map do |ann, i|
            dd = Array(ann.p).map { |para| renderer.render_paragraph(para) }.join
            %(<dt><span class="c">#{i + 1}</span></dt><dd>#{dd}</dd>)
          end
          rows.join
        end
      end
    end
  end
end
