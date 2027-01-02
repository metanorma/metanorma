# frozen_string_literal: true

require "base64"

module Metanorma
  module Html
    module Renderers
      class BlockRenderer
        BLOCK_CHILDREN = {
          paragraphs: :render_paragraph,
          ul: :render_unordered_list,
          ol: :render_ordered_list,
          dl: :render_definition_list,
          sourcecode: :render_sourcecode,
          table: :render_table,
          figure: :render_figure,
          quote: :render_quote,
          formula: :render_formula,
          notes: :render_note,
          requirement: :render_nested_requirement,
          recommendation: :render_nested_requirement,
          permission: :render_nested_requirement,
          admonition: :render_admonition,
          fmt_source: :render_section_source,
        }.freeze

        SIMPLE_CHILDREN = {
          paragraphs: :render_paragraph,
        }.freeze

        # Every block the note model reads; a block missing here is parsed
        # and then silently dropped from the page.
        NOTE_CHILDREN = {
          content: :render_paragraph,
          paragraphs: :render_paragraph,
          semx: :render_note_semx_content,
          ul: :render_unordered_list,
          ol: :render_ordered_list,
          dl: :render_definition_list,
          quote: :render_quote,
          formula: :render_formula,
          sourcecode: :render_sourcecode,
          table: :render_table,
          figure: :render_figure,
          example: :render_example,
        }.freeze

        # Admonitions carry the full block range (BSI commentary lists,
        # NIST historical quotes with attributions).
        ADMONITION_CHILDREN = {
          paragraphs: :render_paragraph,
          semx: :render_note_semx_content,
          ul: :render_unordered_list,
          ol: :render_ordered_list,
          dl: :render_definition_list,
          quote: :render_quote,
          table: :render_table,
          formula: :render_formula,
          sourcecode: :render_sourcecode,
          figure: :render_figure,
        }.freeze

        def render_admonition_children(model)
          render_admonition_text(model) +
            render_block_children(model, children: ADMONITION_CHILDREN)
        end

        # Text written straight into the admonition, with no paragraph
        # around it (the IEEE introduction's disclaimer).
        def render_admonition_text(model)
          return "" if Array(safe_attr(model, :text)).join.strip.empty?

          render_label_paragraph(coordinator.render_mixed_inline(model),
                                 label: nil, label_class: nil)
        end

        # Presentation notes whose body arrives wrapped in a semx slice.
        def render_note_semx_content(semx)
          coordinator.render_semx_content(semx)
        end

        def initialize(coordinator)
          @coordinator = coordinator
        end

        def render_paragraph(p, label: nil, label_class: nil, **_opts)
          return nil if coordinator.skip_coverpage_node?(p)

          attrs = element_attrs(id: safe_attr(p, :id),
                                style: coordinator.alignment_style(safe_attr(p,
                                                                             :alignment)))
          content = coordinator.render_mixed_inline(p)
          render_liquid("_paragraph.html.liquid", {
                          "attrs" => attrs,
                          "content" => content,
                          "label" => label,
                          "label_class" => label_class,
                        })
        end

        # Wraps an already-rendered HTML fragment in a `<p>` opened by the
        # given label span. Used by NoteDrop / ExampleDrop when a note has
        # no paragraph child to host the label (e.g. inline-only content or
        # an empty note). All markup is emitted by `_paragraph.html.liquid`.
        def render_label_paragraph(content_html, label:, label_class:)
          render_liquid("_paragraph.html.liquid", {
                          "attrs" => "",
                          "content" => content_html,
                          "label" => label,
                          "label_class" => label_class,
                        })
        end

        def render_table(table, **_opts)
          return nil if coordinator.skip_coverpage_node?(table)

          attrs = element_attrs(
            id: safe_attr(table, :id),
            class: table_html_classes(table),
          )
          table_id = safe_attr(table, :id)
          name_el = safe_attr(table, :fmt_name) || safe_attr(table, :name)
          if table_id && name_el
            register_table_entry(id: table_id,
                                 text: coordinator.extract_plain_text(name_el))
          end
          col_count = table_column_count(table)

          caption_html = if name_el
                           coordinator.render_inline_element(name_el)
                         end

          colgroup_html = if table.colgroup
                            render_table_colgroup(table.colgroup)
                          end

          # <fn>s inside cells collect here while the sections render,
          # then lift into a visible tfoot block like the native render.
          table_fns = []
          scope = coordinator.next_table_footnote_scope
          fn_context = { fns: table_fns, scope: scope }
          thead_html = tbody_html = nil
          with_table_fn_context(fn_context) do
            thead_html = if table.thead
                           render_table_section(table.thead, "thead")
                         end

            tbody_html = if table.tbody
                           render_table_section(table.tbody, "tbody")
                         end
          end

          tfoot_html = table_tfoot_html(table, fn_context, col_count)

          render_liquid("_table.html.liquid", {
                          "attrs" => attrs,
                          "caption" => caption_html,
                          "summary" => table_summary(table),
                          "colgroup_html" => colgroup_html,
                          "thead_html" => thead_html,
                          "tbody_html" => tbody_html,
                          "tfoot_html" => tfoot_html,
                        }) + footnote_container_anchors(safe_attr(table,
                                                                  :fmt_footnote_container)) +
            Array(safe_attr(table, :bookmark)).map do |b|
              footnote_bookmark_anchors(b)
            end.join
        end

        # The presentation footnote container holds the formatted copy of
        # each footnote body (fmt-fn-body). Its bookmark ids are the xref
        # targets (the in-text <fn> copy keeps only original-id), so emit
        # those anchors without re-rendering the footnote text.
        def render_footnote_container(container, **_opts)
          anchors = footnote_container_anchors(container)
          anchors.empty? ? nil : anchors
        end

        def footnote_container_anchors(container)
          Array(container).map do |c|
            Array(safe_attr(c, :fmt_fn_body)).map do |body|
              footnote_bookmark_anchors(safe_attr(body, :semx))
            end
          end.join
        end

        def footnote_bookmark_anchors(node, out = [])
          return "" if node.nil?

          if node.is_a?(Metanorma::Document::Components::IdElements::Bookmark)
            id = safe_attr(node, :anchor) || safe_attr(node, :id) ||
              safe_attr(node, :original_id)
            out << %(<a id="#{escape_html(id)}"></a>) unless id.to_s.empty?
          end
          if node.respond_to?(:each_mixed_content)
            node.each_mixed_content do |child|
              footnote_bookmark_anchors(child, out) unless child.is_a?(String)
            end
          end
          out.join
        end

        def table_html_classes(table)
          ["table-block", safe_attr(table, :class_attr)]
            .map(&:to_s).reject(&:empty?).join(" ")
        end

        # The summary an author gives a table (its accessible description),
        # for screen readers only, as the old HTML kept it.
        def table_summary(table)
          summary = safe_attr(table, :summary).to_s.strip
          summary.empty? ? nil : escape_html(summary)
        end

        # <fn>s cited under the table (tfoot cells, notes, key) belong to
        # it as much as those in its cells, so these render in the same
        # footnote context before the footnote row is built.
        def table_tfoot_html(table, fn_context, col_count)
          table_fns = fn_context[:fns]
          tfoot_inner = notes_html = key_html = nil
          with_table_fn_context(fn_context) do
            tfoot_inner = render_table_section_rows(table.tfoot) if table.tfoot
            notes_html = table_notes_row(table, col_count)
            key_html = table_key_row(table, col_count)
          end
          return nil unless table.tfoot || (table.note && !table.note.empty?) ||
            table_fns.any? || key_html

          table_fn_html = table_footnotes_row(table_fns, col_count,
                                              fn_context[:scope], table)
          render_liquid("_element.html.liquid", "tag" => "tfoot", "extra_attrs" => "",
                                                "content" => "#{tfoot_inner}#{notes_html}#{key_html}#{table_fn_html}")
        end

        # The table's legend (<key>, or a bare <dl> in older XML) in a
        # spanning tfoot row, as the legacy output places it.
        def table_key_row(table, col_count)
          inner = Array(safe_attr(table, :key)).map { |k| render_key(k) } +
            Array(safe_attr(table, :dl)).map { |dl| render_definition_list(dl).to_s }
          inner = inner.join
          return nil if inner.empty?

          td = render_liquid("_element.html.liquid", "tag" => "td",
                                                     "extra_attrs" => %( colspan="#{col_count}" class="table-key"),
                                                     "content" => inner)
          render_liquid("_element.html.liquid", "tag" => "tr", "extra_attrs" => "",
                                                "content" => td)
        end

        def with_table_fn_context(context)
          saved = coordinator.table_fn_context
          coordinator.table_fn_context = context
          yield
        ensure
          coordinator.table_fn_context = saved
        end

        def table_notes_row(table, col_count)
          return nil unless table.note && !table.note.empty?

          notes_inner = table.note.filter_map { |n| render_note(n) }.join
          render_liquid("_element.html.liquid", "tag" => "tr", "extra_attrs" => "",
                                                "content" => render_liquid("_element.html.liquid", "tag" => "td", "extra_attrs" => %( colspan="#{col_count}" class="table-notes"), "content" => notes_inner))
        end

        # Native parity: <fn>s used inside a table render as visible
        # TableFootnote blocks in a spanning tfoot row.
        def table_footnotes_row(fns, col_count, scope, table = nil)
          bodies = table ? footnote_body_labels(table) : {}
          items = fns.each_with_index.filter_map do |fn, index|
            label = bodies[safe_attr(fn, :id)] ||
              coordinator.footnote_label_text(fn) ||
              safe_attr(fn, :reference)
            next unless label

            body = coordinator.fn_content_html(fn)
            next if body.to_s.empty?

            render_liquid("_table_footnote.html.liquid",
                          "target_id" => "#{scope}-footnote-#{index + 1}",
                          "reference_id" => "#{scope}-fnref-#{index + 1}",
                          "label" => label.to_s, "content" => body)
          end
          return nil if items.empty?

          inner = %(<div class="TableFootnote">#{items.join}</div>)
          render_liquid("_element.html.liquid", "tag" => "tr", "extra_attrs" => "",
                                                "content" => render_liquid("_element.html.liquid", "tag" => "td", "extra_attrs" => %( colspan="#{col_count}" class="table-footnotes"), "content" => inner))
        end

        # The label the presentation XML prints with each footnote body
        # (<fmt-fn-body>), keyed by the footnote id. It can differ from the
        # in-text marker: JIS prints "注a)" under the table for marker "a)".
        # The bodies sit on the table or, for JIS, in a tfoot cell.
        def footnote_body_labels(table)
          cells = Array(safe_attr(table, :tfoot)).flat_map do |tfoot|
            Array(safe_attr(tfoot, :tr)).flat_map { |tr| Array(safe_attr(tr, :td)) }
          end
          [table, *cells].each_with_object({}) do |holder, labels|
            Array(safe_attr(holder, :fmt_footnote_container)).each do |container|
              Array(safe_attr(container, :fmt_fn_body)).each do |body|
                text = footnote_body_label_text(body)
                labels[safe_attr(body, :target)] ||= text if text
              end
            end
          end
        end

        def footnote_body_label_text(body)
          Array(safe_attr(body, :semx)).each do |semx|
            Array(safe_attr(semx, :p)).each do |para|
              Array(safe_attr(para, :fmt_fn_label)).each do |label|
                text = coordinator.extract_plain_text(label).to_s.strip
                return text unless text.empty?
              end
            end
          end
          nil
        end

        def table_column_count(table)
          if table.colgroup&.col && !table.colgroup.col.empty?
            return table.colgroup.col.size
          end

          max_cols = 0
          %i[thead tbody tfoot].each do |section|
            sec = table.public_send(section)
            next unless sec&.tr

            sec.tr.each do |tr|
              cols = 0
              Array(tr.th).each do |th|
                cols += th.colspan && th.colspan > 1 ? th.colspan : 1
              end
              Array(tr.td).each do |td|
                cols += td.colspan && td.colspan > 1 ? td.colspan : 1
              end
              max_cols = cols if cols > max_cols
            end
          end
          max_cols.positive? ? max_cols : 1
        end

        def render_table_colgroup(colgroup)
          colgroup.col&.filter_map do |col|
            attrs = element_attrs(style: col.width ? "width: #{col.width}" : nil)
            render_liquid("_element.html.liquid", "tag" => "col",
                                                  "extra_attrs" => attrs, "content" => "")
          end&.join
        end

        def render_table_section(section, tag_name)
          inner = render_table_section_rows(section)
          render_liquid("_element.html.liquid", "tag" => tag_name,
                                                "extra_attrs" => "", "content" => inner)
        end

        def render_table_section_rows(section)
          section.tr&.filter_map do |tr|
            inner_parts = []
            walked = coordinator.walk_ordered(tr) do |type, obj|
              next unless type == :element

              inner_parts << (render_table_cell(obj) || "")
            end
            unless walked
              Array(tr.th).each do |th|
                inner_parts << (render_table_cell(th, "th") || "")
              end
              Array(tr.td).each do |td|
                inner_parts << (render_table_cell(td, "td") || "")
              end
            end
            render_liquid("_element.html.liquid", "tag" => "tr",
                                                  "extra_attrs" => "", "content" => inner_parts.join)
          end&.join
        end

        def render_unordered_list(ul, **_opts)
          return nil if coordinator.skip_coverpage_node?(ul)

          fmt = safe_attr(ul, :fmt_ul)
          table = fmt && Array(safe_attr(fmt, :table)).first
          return render_fmt_list_table(ul, table, "ul") if table

          nobullet = list_nobullet?(ul)
          labeled = !nobullet &&
            (ul.listitem&.any? { |li| list_label(li) } || false)
          attrs = element_attrs(id: safe_attr(ul, :id),
                                class: (labeled || nobullet) ? "mn-labeled-list" : nil)
          notes = notes_after_items(ul)
          items = Array(ul.listitem).filter_map do |li|
            render_list_item_content(li, labeled: labeled,
                                         notes: notes.fetch(li.object_id, []))
          end
          render_list_with_attached_notes(ul, items, "ul", attrs,
                                          notes.values.flatten)
        end

        BULLETLESS_TYPES = %w(nobullet no-bullet none).freeze

        def list_nobullet?(list)
          type = safe_attr(list, :type_attr) || safe_attr(list, :type)
          BULLETLESS_TYPES.include?(type.to_s)
        end

        HTML_ORDERED_LIST_TYPES = {
          "arabic" => "1", "alphabet" => "a", "alphabet_upper" => "A",
          "roman" => "i", "roman_upper" => "I"
        }.freeze

        def ordered_list_type(list)
          type = safe_attr(list, :type_attr) || safe_attr(list, :type)
          HTML_ORDERED_LIST_TYPES[type.to_s]
        end

        # A list with a rendered form of its own (display="table") carries
        # that form in fmt-ul/fmt-ol; it replaces the semantic list items.
        # The list's id stays on the wrapper so xrefs to the list resolve.
        def render_fmt_list_table(list, table, list_tag)
          content = render_table(table).to_s
          render_liquid("_element.html.liquid", {
                          "tag" => "div",
                          "extra_attrs" => element_attrs(
                            id: safe_attr(list, :id),
                            class: "#{list_tag}_wrap",
                          ),
                          "content" => content,
                        })
        end

        def render_table_cell(cell, force_tag = nil)
          tag_name = force_tag || (cell.is_a?(Metanorma::Document::Components::Tables::HeaderTableCell) ? "th" : "td")
          attrs = element_attrs(
            colspan: safe_attr(cell, :colspan),
            rowspan: safe_attr(cell, :rowspan),
            align: safe_attr(cell, :alignment),
            valign: safe_attr(cell, :vertical_alignment),
          )
          content = wrap_table_cell_content(
            coordinator.render_cell_content(cell).to_s,
          )
          render_liquid("_element.html.liquid", {
                          "tag" => tag_name,
                          "extra_attrs" => attrs,
                          "content" => content,
                        })
        end

        # postMN parity: keep td/th content visually aligned by wrapping
        # all generated content in a paragraph, unless the renderer already
        # emitted exactly one paragraph.
        def wrap_table_cell_content(content)
          html = content.to_s.strip
          return "" if html.empty?
          return html if single_paragraph_html?(html)
          return html if html.match?(/\A<(?:div|ul|ol|dl|table|figure|pre|section)\b/i)

          "<p>#{html}</p>"
        end

        def single_paragraph_html?(html)
          stripped = html.strip
          stripped.start_with?("<p") && stripped.end_with?("</p>") &&
            stripped.scan("</p>").length == 1
        end

        def render_ordered_list(ol, **_opts)
          return nil if coordinator.skip_coverpage_node?(ol)

          fmt = safe_attr(ol, :fmt_ol)
          table = fmt && Array(safe_attr(fmt, :table)).first
          return render_fmt_list_table(ol, table, "ol") if table

          nobullet = list_nobullet?(ol)
          labeled = !nobullet &&
            (ol.listitem&.any? { |li| list_label(li) } || false)
          attrs = element_attrs(id: safe_attr(ol, :id),
                                class: (labeled || nobullet) ? "mn-labeled-list" : nil,
                                start: safe_attr(ol, :start),
                                type: ordered_list_type(ol))
          notes = notes_after_items(ol)
          items = Array(ol.listitem).filter_map do |li|
            render_list_item_content(li, labeled: labeled,
                                         notes: notes.fetch(li.object_id, []))
          end
          render_list_with_attached_notes(ol, items, "ol", attrs,
                                          notes.values.flatten)
        end

        # The notes written between two items, by the id of the item object
        # they follow: they stay with it, inside its <li>.
        def notes_after_items(list)
          items, pending = {}, []
          previous = nil
          ElementOrderTraversal.children(list).each do |child|
            if Array(list.listitem).any? { |li| li.equal?(child) }
              items[previous.object_id] = pending if previous && pending.any?
              previous = child
              pending = []
            elsif Array(safe_attr(list, :note)).any? { |n| n.equal?(child) }
              pending << child if previous
            end
          end
          items
        end

        # Notes after the last item belong to the list: they are rendered
        # after it. `placed` are the ones already set inside an item.
        def render_list_with_attached_notes(list, items, list_tag, attrs, placed)
          items_html = render_liquid("_list.html.liquid", {
                                       "list_tag" => list_tag,
                                       "attrs" => attrs,
                                       "items" => items,
                                     })
          notes = Array(safe_attr(list, :note))
            .reject { |note| placed.any? { |done| done.equal?(note) } }
          note_parts = notes.filter_map { |note| coordinator.render(note) || "" }
          items_html = list_title_html(list) + items_html
          return items_html if note_parts.empty?

          note_html = render_liquid("_element.html.liquid", {
                                      "tag" => "div",
                                      "extra_attrs" => element_attrs(
                                        class: "list-attached-notes",
                                      ),
                                      "content" => note_parts.join,
                                    })
          items_html + note_html
        end

        def list_title_html(list)
          name = safe_attr(list, :fmt_name) || safe_attr(list, :name)
          return "" unless name

          title = coordinator.render_inline_element(name).to_s.strip
          return "" if title.empty?

          render_liquid("_element.html.liquid", {
                          "tag" => "p",
                          "extra_attrs" => element_attrs(class: "list-title"),
                          "content" => title,
                        })
        end

        def render_list_item_content(li, labeled: false, notes: [])
          li_id = safe_attr(li, :id)
          attrs = li_id ? %( id="#{escape_html(li_id)}") : ""
          label = labeled ? list_label(li) : nil
          inner = if label
                    coordinator.render_mixed_content_in_order(
                      li,
                      skip_classes: [Metanorma::Document::Components::Inline::FmtNameElement],
                    )
                  else
                    coordinator.render_mixed_content_in_order(li)
                  end
          render_liquid("_list_item.html.liquid", "attrs" => attrs,
                                                  "label" => label && escape_html(label),
                                                  "content" => inner.to_s + notes.map { |n| coordinator.render(n) }.join)
        end

        # Label glyph for a list item, taken from the presentation XML
        # (the item's fmt-name/autonum). The presentation XML is
        # authoritative for the bullet or number; when present it is
        # rendered as the item marker and the browser's own list-style
        # marker is suppressed (see components/lists.css).
        def list_label(li)
          fmt_name = coordinator.safe_attr(li, :fmt_name)
          return nil unless fmt_name

          label = coordinator.extract_plain_text(fmt_name).strip
          return nil if label.empty?

          label == "o" ? "•" : label
        end

        # Key (legend) block: title, definition list and paragraphs, as
        # rendered for a figure key. Needed for keys that sit directly in a
        # table cell, which have no figure to carry them.
        def render_key(key)
          parts = []
          name = safe_attr(key, :name)
          if name
            title = (coordinator.render_inline_element(name) || "").strip
            parts << "<p class=\"key-title\"><b>#{title}</b></p>" unless title.empty?
          end
          dl = safe_attr(key, :dl)
          parts << (render_definition_list(dl) || "") if dl
          Array(safe_attr(key, :p)).each do |para|
            parts << (coordinator.render_paragraph(para) || "")
          end
          parts.join
        end

        def render_definition_list(dl, **_opts)
          if dl.is_a?(Array)
            parts = dl.filter_map { |item| render_definition_list(item) }
            return parts.empty? ? nil : parts.join
          end
          return nil if coordinator.skip_coverpage_node?(dl)

          attrs = element_attrs(id: safe_attr(dl, :id))
          terms = dl.dt&.each_with_index&.map do |dt, i|
            dt_html = coordinator.render_mixed_inline(dt)
            dd = dl.dd&.[](i)
            dd_html = dd ? coordinator.render_mixed_inline(dd) : nil
            dt_attrs = element_attrs(id: safe_attr(dt, :id))
            { "dt" => dt_html, "dt_attrs" => dt_attrs, "dd" => dd_html }
          end || []
          html = render_liquid("_definition_list.html.liquid", {
                                 "attrs" => attrs,
                                 "terms" => terms,
                               })
          attached_notes_html(dl, list_title_html(dl) + html)
        end

        # Notes attached to a rendered list container (dl notes are not
        # list items); emitted after the list body so they are not dropped.
        def attached_notes_html(list, html)
          note_parts = Array(safe_attr(list, :note))
            .filter_map { |note| coordinator.render(note) || "" }
          return html if note_parts.empty?

          html + render_liquid("_element.html.liquid", {
                                 "tag" => "div",
                                 "extra_attrs" => element_attrs(
                                   class: "list-attached-notes",
                                 ),
                                 "content" => note_parts.join,
                               })
        end

        def render_figure(figure, **_opts)
          return nil if coordinator.skip_coverpage_node?(figure)

          drop = Drops::FigureDrop.from_model(figure,
                                              renderer: coordinator.renderer_context)
          render_liquid("_figure.html.liquid", { "block" => drop })
        end

        # Image maps render as their wrapped figure(s): the href
        # rewriting they carry is an SVG asset transformation, not
        # page markup.
        def render_svgmap(svgmap, **)
          @svgmap = svgmap
          render_wrapped_figures(svgmap, **)
        ensure
          @svgmap = nil
        end

        def render_imagemap(imagemap, **)
          render_wrapped_figures(imagemap, **)
        end

        def render_wrapped_figures(container, **opts)
          Array(safe_attr(container, :figure)).map do |fig|
            render_figure(fig, **opts)
          end.join
        end

        def render_image(image)
          svg_xml = site_svg(safe_attr(image, :inline_svg))
          if svg_xml && !svg_xml.empty?
            # Native parity: isodoc inlines embedded SVG markup (its text
            # nodes are page text), not a base64 <img> data URI.
            return render_inline_svg(svg_xml,
                                     inline_svg_image_attrs(image, svg_xml))
          end

          src = image_source(image)
          raster = !svg_source?(src)
          attrs = element_attrs(
            id: safe_attr(image, :id),
            src: src,
            alt: safe_attr(image, :alt),
            loading: "lazy",
            decoding: "async",
            **(raster ? image_dimension_attrs(image) : {}),
          )
          render_liquid("_image.html.liquid", { "attrs" => attrs })
        end

        # An svg root sitting directly under <figure> -- the collection
        # svgmap processing unnests the <image> wrapper around it -- has no
        # <image> attributes; the wrapper still carries the figure-svg class
        # and the svg root's own dimensions.
        def render_figure_svg(svg_xml)
          svg_xml = site_svg(svg_xml)
          return nil if svg_xml.nil? || svg_xml.empty?

          render_inline_svg(svg_xml, inline_svg_image_attrs(nil, svg_xml))
        end

        def render_inline_svg(svg_xml, attrs)
          render_liquid("_element.html.liquid", {
                          "tag" => "span",
                          "extra_attrs" => element_attrs(**attrs),
                          "content" => clean_inline_svg(svg_xml),
                        })
        end

        CSS_DIMENSION = /
          \A(\d+(?:\.\d+)?)
          (mm|cm|in|pt|pc|px|%|em|rem|ex|ch|vw|vh|vmin|vmax)?
          \z
        /ix

        # Non-auto width/height pairs declared on the image.
        def image_dimensions(image)
          %i[width height].filter_map do |dim|
            value = safe_attr(image, dim).to_s.strip
            next if value.empty? || value.casecmp?("auto")

            [dim, value]
          end
        end

        # HTML width/height attributes accept non-negative integers only;
        # document dimensions in CSS units (mm, %, ...) move to the style
        # attribute.
        def image_dimension_attrs(image)
          attrs = {}
          style = []
          image_dimensions(image).each do |dim, value|
            if value.match?(/\A\d+\z/)
              attrs[dim] = value
            elsif (css = css_dimension(value))
              style << "#{dim}: #{css}"
            end
          end
          attrs[:style] = style.join("; ") unless style.empty?
          attrs
        end

        # Inline SVG images get the declared dimensions on the wrapper (the
        # SVG itself is stripped of fixed sizing), plus an accessible name
        # from the image's alt text. Without dimensions on the image, the
        # SVG root's own width/height supply the size.
        def inline_svg_image_attrs(image, svg_xml)
          attrs = { id: safe_attr(image, :id), class: "figure-svg" }
          dims = image_dimensions(image)
          dims = svg_root_dimensions(svg_xml) if dims.empty?
          style = dims.filter_map do |dim, value|
            css = css_dimension(value)
            "#{dim}: #{css}" if css
          end
          attrs[:style] = style.join("; ") unless style.empty?
          alt = safe_attr(image, :alt).to_s.strip
          unless alt.empty?
            attrs[:role] = "img"
            attrs[:"aria-label"] = alt
          end
          attrs
        end

        def svg_root_dimensions(svg_xml)
          tag = svg_xml.to_s[/<svg\b[^>]*>/m].to_s
          %i[width height].filter_map do |dim|
            value = tag[/\s#{dim}="([^"]*)"/i, 1].to_s.strip
            next if value.empty? || value.casecmp?("auto")

            [dim, value]
          end
        end

        # A CSS length for a document dimension: integers are CSS pixels,
        # CSS units stay as written; anything else yields nil.
        def css_dimension(value)
          m = CSS_DIMENSION.match(value) or return nil

          m[2] ? value : "#{value}px"
        end

        # postMN parity: browser-native lazy loading; SVGs stay responsive
        # by dropping their fixed dimensions.
        def svg_source?(src)
          src.to_s.match?(/\.svg(?:[?#]|$)/i)
        end

        # Inline SVG is already document content. Adjust only the opening
        # tag's fixed sizing attributes, leaving all other SVG content
        # untouched.
        def clean_inline_svg(svg_xml)
          svg_xml.to_s.sub(/<svg\b[^>]*>/m) do |tag|
            cleaned = tag.gsub(
              /\s(?:preserveAspectRatio|width|height)="[^"]*"/i,
              "",
            )
            style = cleaned.match(/\sstyle="([^"]*)"/)
            if style
              rules = style[1].split(";").map(&:strip).reject do |rule|
                rule.empty? || rule.match?(/\A(?:width|height)\s*:/i)
              end
              cleaned = if rules.empty?
                          cleaned.sub(/\sstyle="[^"]*"/, "")
                        else
                          cleaned.sub(/\sstyle="[^"]*"/,
                                      %( style="#{rules.join('; ')}"))
                        end
            end
            cleaned
          end
        end

        # In a multi-page site the diagram's links go through the site.
        def site_svg(svg_xml)
          resolver = coordinator.link_resolver
          return svg_xml unless resolver && svg_xml && !svg_xml.empty?

          SvgLinks.call(svg_xml, resolver, SvgLinks.replacements(@svgmap))
        end

        def image_source(image)
          svg_xml = safe_attr(image, :inline_svg)
          if svg_xml && !svg_xml.empty?
            "data:image/svg+xml;base64,#{Base64.strict_encode64(svg_xml)}"
          else
            safe_attr(image, :source)
          end
        end

        def render_video(video)
          attrs = element_attrs(
            id: safe_attr(video, :id),
            src: safe_attr(video, :src),
          )
          render_liquid("_video.html.liquid", { "attrs" => attrs })
        end

        def render_audio(audio)
          attrs = element_attrs(
            id: safe_attr(audio, :id),
            src: safe_attr(audio, :src),
          )
          render_liquid("_audio.html.liquid", { "attrs" => attrs })
        end

        def render_note(note, **_opts)
          return nil if coordinator.skip_coverpage_node?(note)

          drop = Drops::NoteDrop.from_model(note,
                                            renderer: coordinator.renderer_context)
          render_liquid("_note.html.liquid", { "block" => drop })
        end

        def render_example(example, **_opts)
          return nil if coordinator.skip_coverpage_node?(example)

          drop = Drops::ExampleDrop.from_model(example,
                                               renderer: coordinator.renderer_context)
          render_liquid("_example.html.liquid", { "block" => drop })
        end

        def render_form(form, **_opts)
          return nil if coordinator.skip_coverpage_node?(form)

          attrs = element_attrs(id: form.id, name: form.name,
                                class: form.class_attr, action: form.action)
          content = coordinator.render_ordered_content(form)
          render_liquid("_element.html.liquid", {
                          "tag" => "form",
                          "extra_attrs" => attrs,
                          "content" => content,
                        })
        end

        # A <pre> holds a title, mixed inline text and notes. Notes are
        # blocks, so the title and notes sit outside the <pre>.
        def render_literal_block(pre)
          return nil if coordinator.skip_coverpage_node?(pre)

          attrs = element_attrs(id: pre.id, title: pre.alt)
          body = render_liquid("_element.html.liquid", {
                                 "tag" => "pre",
                                 "extra_attrs" => attrs,
                                 "content" => literal_block_content(pre),
                               })
          notes = Array(pre.note).map { |note| coordinator.render(note) }
          [literal_block_title(pre), body, *notes].join
        end

        def literal_block_title(pre)
          return unless pre.name

          render_liquid("_element.html.liquid", {
                          "tag" => "p",
                          "extra_attrs" => element_attrs(id: pre.name.id,
                                                         class: "LiteralTitle"),
                          "content" => coordinator.render_mixed_inline(pre.name),
                        })
        end

        def literal_block_content(pre)
          parts = []
          coordinator.walk_ordered(pre) do |type, node|
            case type
            when :text then parts << escape_html(node)
            when :tab then parts << "\t"
            else
              next if node.equal?(pre.name) || Array(pre.note).any? { |n| n.equal?(node) }

              parts << coordinator.render_inline_element(node)
            end
          end
          parts.join
        end
        private :literal_block_title, :literal_block_content

        def render_sourcecode(sc, **_opts)
          return nil if coordinator.skip_coverpage_node?(sc)

          drop = Drops::SourcecodeDrop.from_model(sc,
                                                  renderer: coordinator.renderer_context)
          render_liquid("_sourcecode.html.liquid", { "block" => drop })
        end

        # A <sourcecode> body may carry embedded document elements:
        # semx/xref cross-references into the listing (hyperlinked
        # schemas), bookmarks, footnotes. Text runs render highlighted as
        # usual; elements render as their inline HTML inside the code, as
        # the legacy IsoDoc engine did (it walked the listing's children).
        # The body is a typed mixed-content model, walked in order with
        # SourcecodeBody#listing_nodes, which also yields the listing's
        # XML comments (each_mixed_content drops them) and leaves out a
        # reference whose rendered copy follows it; a comment stays
        # literal code text.
        def render_code_body_html(body, lang: nil)
          parts = []
          body.listing_nodes.each do |child|
            parts << if child.is_a?(Metanorma::Document::Components::AncillaryBlocks::SourcecodeBody::Comment)
                       SourceHighlighter.highlight("<!--#{child.text}-->",
                                                   lang: lang)
                     else
                       render_code_child(child, lang: lang)
                     end
          end
          parts.join
        end

        # An element without mixed children (xref, concept, ...) keeps
        # its plain text, as the listing's decoded text does.
        def render_code_node(node, lang: nil)
          children = Metanorma::Document::Components::AncillaryBlocks::SourcecodeBody
            .without_rendered_sources(node.each_mixed_content.to_a)
          html = children.map { |child| render_code_child(child, lang: lang) }
            .join
          return html unless html.empty?

          SourceHighlighter.highlight(
            coordinator.extract_plain_text(node, strip: false).to_s,
            lang: lang,
          )
        end

        def render_code_child(child, lang: nil)
          return SourceHighlighter.highlight(child, lang: lang) if child.is_a?(String)

          render_code_element(child, lang: lang)
        end

        def render_code_element(el, lang: nil)
          case el
          when Metanorma::Document::Components::ReferenceElements::Callout
            escape_html("<#{Array(el.text).join}>")
          when Metanorma::Document::Components::Inline::FnElement
            # A footnote in the listing is a footnote: a marker in the
            # code, its text in the footnote list (not inside the <pre>).
            # The marker template ends in a newline; inside <pre> that
            # would break the code line, so it is trimmed.
            marker = coordinator.render_fn(el, popup: false).to_s.strip
            # A footnote without a reference has no marker: its text stays
            # in place rather than vanishing.
            return marker unless marker.empty?

            SourceHighlighter.highlight(
              Metanorma::Document::Components::AncillaryBlocks::SourcecodeBody
                .footnote_text(el), lang: lang
            )
          when Metanorma::Document::Components::IdElements::Bookmark
            id = safe_attr(el, :anchor) || safe_attr(el, :id)
            %(<a id="#{escape_html(id.to_s)}"></a>)
          when Metanorma::Document::Components::Inline::FmtXrefElement,
               Metanorma::Document::Components::Inline::XrefElement
            code_xref_html(el, lang: lang)
          when Lutaml::Model::Serializable
            # Presentation wrappers (semx, highlight spans) and anything
            # else: the wrapper drops, its content keeps, matching the
            # listing's decoded text.
            render_code_node(el, lang: lang)
          else
            SourceHighlighter.highlight(el.to_s, lang: lang)
          end
        end

        def code_xref_html(xref, lang: nil)
          inner = render_code_node(xref, lang: lang)
          target = safe_attr(xref, :target)
          return inner unless target

          href = coordinator.internal_href(target.to_s) || "##{target}"
          %(<a class="xref" href="#{escape_html(href)}">#{inner}</a>)
        end

        def render_formula(formula, **_opts)
          return nil if coordinator.skip_coverpage_node?(formula)

          drop = Drops::FormulaDrop.from_model(formula,
                                               renderer: coordinator.renderer_context)
          render_liquid("_formula.html.liquid", { "block" => drop }) +
            footnote_container_anchors(safe_attr(formula,
                                                 :fmt_footnote_container))
        end

        QUOTE_CHILDREN = {
          paragraphs: %i[self render_paragraph],
          ul: %i[self render_unordered_list],
          ol: %i[self render_ordered_list],
          dl: %i[self render_definition_list],
          table: %i[self render_table],
          figure: %i[self render_figure],
          formula: %i[self render_formula],
          sourcecode: %i[self render_sourcecode],
          note: %i[coordinator render_note],
          bookmark: %i[coordinator render_bookmark],
        }.freeze

        def render_quote(quote, **_opts)
          return nil if coordinator.skip_coverpage_node?(quote)

          attrs = element_attrs(id: safe_attr(quote, :id), class: "quote")
          content = quote_children_html(quote)
          attribution_html = if quote.attribution
                               quote_attribution_html(quote.attribution)
                             else
                               quote_author_source_attribution(quote)
                             end
          render_liquid("_quote.html.liquid", {
                          "attrs" => attrs,
                          "content" => content,
                          "attribution" => attribution_html,
                        })
        end

        # <attribution> holds paragraphs, not mixed text: render their
        # inline content (the rendered "— author, source" line).
        def quote_attribution_html(attribution)
          Array(attribution.p).map do |para|
            coordinator.render_mixed_inline(para)
          end.join
        end

        def quote_children_html(quote)
          order = quote.respond_to?(:element_order) ? quote.element_order : nil
          unless order.is_a?(Array) && !order.empty?
            return quote_children_declared_html(quote)
          end

          xml_mapping = quote.class.mappings_for(:xml, quote.lutaml_register)
          return quote_children_declared_html(quote) unless xml_mapping

          element_to_attr = ElementOrderTraversal.element_to_attr_map(xml_mapping)
          indices = Hash.new(0)
          order.filter_map do |entry|
            next unless entry.element?

            attr = element_to_attr[entry.name]
            spec = attr && QUOTE_CHILDREN[attr]
            next unless spec

            values = Array(safe_attr(quote, attr))
            value = values[indices[attr]]
            indices[attr] += 1
            render_quote_child(value, spec) unless value.nil?
          end.join
        end

        def quote_children_declared_html(quote)
          QUOTE_CHILDREN.flat_map do |attr, spec|
            Array(safe_attr(quote, attr)).filter_map do |child|
              render_quote_child(child, spec)
            end
          end.join
        end

        def render_quote_child(child, spec)
          receiver, method = spec
          target = receiver == :coordinator ? coordinator : self
          target.public_send(method, child) || ""
        end

        # Quotes carry the attribution as author + source children
        # (native: "— {author}, {source}").
        def quote_author_source_attribution(quote)
          author = safe_attr(safe_attr(quote, :author), :text)
          source = safe_attr(quote, :source)
          source_text = if source
                          coordinator.extract_plain_text(source).to_s.strip
                        end
          parts = [author, source_text].compact.reject(&:empty?)
          return nil if parts.empty?

          escape_html("— #{parts.join(', ')}")
        end

        def render_admonition(admonition, **_opts)
          return nil if coordinator.skip_coverpage_node?(admonition)

          drop = Drops::AdmonitionDrop.from_model(admonition,
                                                  renderer: coordinator.renderer_context)
          render_liquid("_admonition.html.liquid", { "block" => drop })
        end

        def render_bookmark(bookmark, **_opts)
          # Presentation XML moves the bookmark's id into @anchor (with
          # @id kept only as the internal uuid on the base class); xrefs
          # target the anchor value, so that is the rendered id.
          id = safe_attr(bookmark, :anchor) || safe_attr(bookmark, :id) ||
            safe_attr(bookmark, :original_id)
          render_liquid("_bookmark.html.liquid", {
                          "id" => escape_html(id.to_s),
                        })
        end

        # The rendered attribution of a section adopted from another
        # document (<fmt-source> directly in a clause), shown as its own
        # paragraph where it stands.
        def render_section_source(source, **_opts)
          content = coordinator.render_mixed_inline(source).to_s.strip
          return nil if content.empty?

          render_liquid("_element.html.liquid", {
                          "tag" => "div",
                          "extra_attrs" => element_attrs(class: "source"),
                          "content" => "<p>#{content}</p>",
                        })
        end

        def render_block_children(model, children:, first_paragraph_label: nil,
                                 first_paragraph_label_class: nil)
          parts = []
          label_applied = first_paragraph_label.nil?

          children_in_order(model, children.keys).each do |attr, v|
            render_method = children[attr]
            if !label_applied && render_method == :render_paragraph
              parts << (render_paragraph(v,
                                         label: first_paragraph_label,
                                         label_class: first_paragraph_label_class) || "")
            else
              unless label_applied
                parts << render_label_paragraph("",
                                                label: first_paragraph_label,
                                                label_class: first_paragraph_label_class)
              end
              parts << (public_send(render_method, v) || "")
            end
            label_applied = true
          end

          unless label_applied
            parts.unshift(render_label_paragraph("",
                                                 label: first_paragraph_label,
                                                 label_class: first_paragraph_label_class))
          end

          parts.join
        end

        # [[attribute, child]] for the given attributes, in the order the
        # document has them. A model built in code has no recorded order:
        # its children come in the order of `attrs`.
        def children_in_order(model, attrs)
          declared = attrs.flat_map do |attr|
            Array(safe_attr(model, attr)).map { |child| [attr, child] }
          end
          written = ElementOrderTraversal.children(model)
          position = written.each_with_index
            .to_h { |child, index| [child.object_id, index] }
          return declared unless declared.all? { |_, c| position.key?(c.object_id) }

          declared.sort_by { |_, child| position[child.object_id] }
        end

        def render_note_children(model, **)
          render_block_children(model, children: NOTE_CHILDREN, **)
        end

        def render_simple_children(model)
          render_block_children(model, children: SIMPLE_CHILDREN)
        end

        # Requirements nested in a block container (conformance-class
        # requirements inside annex examples) dispatch through the main
        # renderer's registered requirement render.
        def render_nested_requirement(req)
          coordinator.render(req)
        end

        def render_full_block_children(model, first_paragraph_label: nil,
                                       first_paragraph_label_class: nil)
          render_block_children(model, children: BLOCK_CHILDREN,
                                       first_paragraph_label: first_paragraph_label,
                                       first_paragraph_label_class: first_paragraph_label_class)
        end

        private

        attr_reader :coordinator

        def safe_attr(obj, method_name)
          coordinator.safe_attr(obj, method_name)
        end

        def escape_html(text)
          coordinator.escape_html(text)
        end

        def element_attrs(**attrs)
          coordinator.element_attrs(**attrs)
        end

        def render_liquid(template_name, assigns)
          coordinator.render_liquid(template_name, assigns)
        end

        def register_table_entry(id:, text:)
          coordinator.register_table_entry(id: id, text: text)
        end
      end
    end
  end
end
