# frozen_string_literal: true

module Metanorma
  module Html
    module Drops
      class SourcecodeDrop < BlockElementDrop
        attr_reader :lang, :name_html, :code_html, :annotations_html,
                    :key_title

        def initialize(id: nil, lang: nil, name_html: nil, code_html: nil,
css_class: nil, annotations_html: nil, key_title: nil)
          @id = id
          @lang = lang
          @name_html = name_html
          @code_html = code_html
          @css_class = css_class
          @annotations_html = annotations_html
          @key_title = key_title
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
          code_html = if raw_body.match?(EMBEDDED_INLINE_TAG)
                        renderer.render_code_body_html(raw_body, lang: lang)
                      else
                        SourceHighlighter.highlight(code_text, lang: lang)
                      end

          new(
            id: id,
            lang: lang,
            name_html: name_html,
            code_html: code_html,
            css_class: "sourcecode",
            annotations_html: annotations_key_html(sc, renderer),
            key_title: annotations_key_title(sc, renderer),
          )
        end

        # Real element tags in the body's raw (markup-encoded) content:
        # hyperlinked listings carry semx/xref/bookmark elements among
        # the code. Code angle brackets are entities in this form, so a
        # literal tag here is always a document element.
        EMBEDDED_INLINE_TAG = %r{<(semx|bookmark|xref|fmt-xref)\b}

        # The localised heading of the callout list, which the presentation
        # XML puts in <fmt-sourcecode><dl><name>.
        def self.annotations_key_title(sc, renderer)
          dl = renderer.safe_attr(renderer.safe_attr(sc, :fmt_sourcecode), :dl)
          name = renderer.safe_attr(dl, :fmt_name) ||
            renderer.safe_attr(dl, :name)
          title = name && renderer.extract_plain_text(name)
          renderer.escape_html(title.to_s.empty? ? "Key" : title)
        end

        # Callout annotations render as a Key definition list under the
        # code, like the native isodoc figdl block. Callouts are numbered
        # in document order.
        def self.annotations_key_html(sc, renderer)
          annotations = Array(renderer.safe_attr(sc, :callout_annotations))
          return nil if annotations.empty?

          rows = annotations.each_with_index.map do |ann, i|
            dd = Array(ann.p).map { |para| renderer.render_paragraph(para) }.join
            %(<dt><span class="sl-comment">#{i + 1}</span></dt><dd>#{dd}</dd>)
          end
          rows.join
        end
      end
    end
  end
end
