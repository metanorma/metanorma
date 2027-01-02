# frozen_string_literal: true

module Metanorma
  module Html
    module Renderers
      class InlineRenderer
        def initialize(coordinator)
          @coordinator = coordinator
        end

        # The block is inspected (not just forwarded), so the parameter
        # stays named: anonymous & forwarding cannot reference block.
        def walk_ordered(node, allow_filter: nil, &block)
          return false unless node.is_a?(Lutaml::Model::Serializable)
          unless node.element_order.is_a?(Array) && !node.element_order.empty?
            return walk_declared_order(node, allow_filter, &block)
          end

          xml_mapping = node.class.mappings_for(:xml, node.lutaml_register)
          return false unless xml_mapping

          element_to_attr =
            Renderers::ElementOrderTraversal.element_to_attr_map(xml_mapping)

          skip_indices = build_semx_skip_set(node)

          indices = Hash.new(0)

          node.element_order.each_with_index do |el, i|
            next if skip_indices.include?(i)

            if el.text?
              text = el.text_content
              yield :text, text if text && block
            elsif el.element?
              if el.name == "tab"
                yield :tab, nil if block
                next
              end

              attr_name = element_to_attr[el.name]
              next unless attr_name

              next if allow_filter && !allow_filter.include?(attr_name)

              coll = node.public_send(attr_name)
              obj = if coll.is_a?(Array)
                      idx = indices[attr_name]
                      indices[attr_name] += 1
                      coll[idx]
                    else
                      coll
                    end
              yield :element, obj if obj && block
            end
          end
          true
        end

        # Models that declare neither mixed nor ordered content capture no
        # element_order (lutaml-model records document order only for
        # mixed/ordered mappings) — the term <fmt-definition> container
        # and its <semx> slice, requirement components. Their declared
        # element-mapping order is the document order the parse filled,
        # so walk the mapping instead of silently returning nothing.
        def walk_declared_order(node, allow_filter, &block)
          xml_mapping = node.class.mappings_for(:xml, node.lutaml_register)
          return false unless xml_mapping

          content_rule = xml_mapping.content_mapping
          if content_rule && block
            Array(safe_attr(node, content_rule.to)).each do |text|
              yield :text, text if text.is_a?(String)
            end
          end

          return true unless block

          xml_mapping.mapping_elements_hash.each_value do |rules|
            Array(rules).each do |rule|
              next if allow_filter && !allow_filter.include?(rule.to)

              Array(safe_attr(node, rule.to)).each do |child|
                next unless child.is_a?(Lutaml::Model::Serializable)

                yield :element, child
              end
            end
          end
          true
        end

        def build_semx_skip_set(node)
          skip_after = {
            "link" => "semx",
            "xref" => "semx",
            "eref" => "semx",
            "stem" => nil,
            "concept" => "fmt-concept",
            "refterm" => nil,
            "renderterm" => nil,
            "origin" => "semx",
          }
          # refterm is semantic-only inside <concept>, but a related-term
          # semx renders it as escaped literal text (native parity).
          if node.is_a?(Metanorma::Document::Components::Inline::SemxElement)
            skip_after = skip_after.except("refterm")
          end
          skip = {}
          node.element_order.each_with_index do |el, i|
            next unless el.element?

            next_tag = skip_after[el.name]
            next unless next_tag

            next_el = node.element_order[i + 1]
            if next_tag.nil?
              skip[i] = true
            elsif next_el&.element? && next_el.name == next_tag
              skip[i] = true
            end
          end
          skip
        end

        def render_cell_content(cell)
          parts = []
          walked = walk_ordered(cell) do |type, obj|
            case type
            when :text
              parts << escape_html(obj)
            when :tab
              parts << "  "
            when :element
              parts << if coordinator.block_element?(obj)
                         coordinator.render(obj) || ""
                       elsif shadowed_stem?(cell, obj)
                         ""
                       else
                         render_inline_element(obj) || ""
                       end
            end
          end
          unless walked
            parts << (render_mixed_content_in_order(cell) || "")
          end
          parts.join
        end

        def render_mixed_inline(node)
          if node.is_a?(Lutaml::Model::Serializable) && node.element_order && !node.element_order.empty?
            render_ordered_inline(node)
          elsif node.is_a?(Lutaml::Model::Serializable)
            parts = []
            node.each_mixed_content do |child|
              if child.is_a?(String)
                parts << escape_html(child) unless layout_whitespace?(node, child)
              else
                parts << (shadowed_stem?(node, child) ? "" : render_inline_element(child) || "")
              end
            end
            parts.join
          else
            render_inline_collections(node)
          end
        end

        def layout_whitespace?(node, text)
          ElementOrderTraversal.layout_whitespace?(node, text)
        end

        # A presentation <fmt-stem> restates the semantic <stem> its <semx>
        # names as its source; rendering both prints that formula twice. The
        # stem is hidden only when that replacement actually renders, so
        # suppression and rendering cannot disagree.
        def shadowed_stem?(node, element)
          return false unless element.is_a?(Metanorma::Document::Components::Inline::StemInlineElement) &&
            node.respond_to?(:fmt_stem)

          id = safe_attr(element, :id)
          !id.nil? && Array(node.fmt_stem).any? do |fmt|
            semx = Array(fmt.semx).first
            semx && semx.source == id && stem_semx_renders?(semx)
          end
        end

        # Whether render_fmt_stem will produce output for +semx+, without
        # serializing the MathML models: the suppression probe used to call
        # render_fmt_stem itself, serializing every stem twice.
        def stem_semx_renders?(semx)
          math = Array(semx.math)
          ascii = Array(semx.asciimath)
          present = math.reject { |m| Array(m.element_order).empty? }
          return true if present.any?
          return true if ascii.any? { |a| !a.text.to_s.strip.empty? }
          return false unless math.empty? && ascii.empty?

          !render_semx_content(semx).to_s.strip.empty?
        end

        def render_ordered_inline(node)
          parts = []
          walked = walk_ordered(node) do |type, obj|
            case type
            when :text
              parts << escape_html(obj) unless layout_whitespace?(node, obj)
            when :tab
              parts << "  "
            when :element
              parts << (shadowed_stem?(node, obj) ? "" : render_inline_element(obj) || "")
            end
          end
          unless walked
            node.each_mixed_content do |child|
              if child.is_a?(String)
                parts << escape_html(child) unless layout_whitespace?(node, child)
              else
                parts << (shadowed_stem?(node, child) ? "" : render_inline_element(child) || "")
              end
            end
          end
          parts.join
        end

        # A formatted title split into its caption labels (the number
        # spans, delimiters included) and the text that remains outside
        # them: a number-only title reads empty once the labels are gone.
        def caption_label_split(node)
          state = [0, []]
          walked = walk_ordered(node) do |type, obj|
            split_title_item(state, type, obj)
          end
          unless walked
            node.each_mixed_content do |child|
              split_title_item(state, *mixed_item(child))
            end
          end
          [state.first, state.last.join]
        end

        # state is [label count, text parts].
        def split_title_item(state, type, obj)
          if type == :text
            state.last << obj.to_s
          elsif caption_label_span?(obj)
            state[0] += 1
          else
            state.last << coordinator.extract_plain_text(obj).to_s
          end
        end

        def mixed_item(child)
          child.is_a?(String) ? [:text, child] : [:element, child]
        end

        def caption_label_span?(element)
          source_class = BaseRenderer::SPAN_ROLE_CLASSES.key("caption-label")
          element.is_a?(Metanorma::Document::Components::Inline::SpanElement) &&
            safe_attr(element, :class_attr).to_s == source_class
        end

        def render_em(el)
          render_inline_tag("em", el)
        end

        def render_strong(el)
          render_inline_tag("strong", el)
        end

        def render_tt(el)
          render_inline_tag("tt", el)
        end

        def render_sub(el)
          render_inline_tag("sub", el)
        end

        def render_sup(el)
          render_inline_tag("sup", el)
        end

        def render_small_caps(el)
          render_inline_tag("span", el, class: "small-caps")
        end

        def render_underline(el)
          render_inline_tag("u", el)
        end

        def render_strike(el)
          render_inline_tag("s", el)
        end

        # Change marks (amendment text): the classes the old HTML used.
        def render_add(el)
          render_inline_tag("ins", el, class: "addition")
        end

        def render_del(el)
          render_inline_tag("del", el, class: "deletion")
        end

        def render_br(*)
          render_liquid("_br.html.liquid", {})
        end

        def render_ruby(ruby)
          annotation = safe_attr(ruby, :pronunciation) ||
            safe_attr(ruby, :annotation)
          annotation_value = annotation && safe_attr(annotation, :value)
          annotation_value ||= Array(safe_attr(ruby, :ruby_text)).join
          render_liquid("_ruby.html.liquid",
                        "base" => ruby_base_text(ruby),
                        "annotation" => annotation_value)
        end

        # Semantic form: the annotated text is the ruby's own mixed
        # content; presentation form: the rb element carries it.
        def ruby_base_text(ruby)
          base = safe_attr(ruby, :ruby_base)
          source = base || ruby
          Array(safe_attr(source, :text)).join
        end

        def render_tab(*)
          "  "
        end

        def render_span(el)
          xml_class = safe_attr(el, :class_attr).to_s
          html_class = html_class_for_span(xml_class) unless xml_class.empty?
          attrs = element_attrs(style: safe_attr(el, :style), class: html_class)
          content = render_mixed_inline(el)
          render_liquid("_inline_span.html.liquid", {
                          "attrs" => attrs,
                          "content" => content,
                        })
        end

        def render_fn_inline(el)
          render_fn(el)
        end

        def render_stem(_el)
          nil
        end

        # Semantic <stem> blocks (StemInlineElement) carry canonical math;
        # isodoc renders them as a stem span holding the MathML (whose
        # text nodes stay part of the page text) or the AsciiMath source.
        def render_stem_inline(el)
          return nil if el.nil?

          math = Array(el.math).filter_map do |m|
            m.to_xml if m.respond_to?(:to_xml)
          end.join
          unless math.empty?
            return render_liquid("_stem_span.html.liquid",
                                 { "data_attrs" => "", "text" => math })
          end

          text = Array(el.asciimath).filter_map do |a|
            a.is_a?(String) ? a : a.text
          end.join
          return nil if text.empty?

          render_liquid("_stem_span.html.liquid",
                        { "data_attrs" => "", "text" => escape_html(text) })
        end

        def render_semx_inline(el)
          render_semx_content(el)
        end

        # Native parity: a <refterm> outside <concept> (failed related-term
        # lookup) renders as escaped literal markup text.
        def render_refterm(el)
          text = safe_attr(el, :text).to_s
          return "" if text.empty?

          "&lt;refterm&gt;#{escape_html(text)}&lt;/refterm&gt;"
        end

        def render_fmt_preferred_inline(el)
          parts = []
          safe_attr(el, :semx)&.each do |s|
            parts << (render_inline_element(s) || "")
          end
          safe_attr(el, :p)&.each do |p|
            parts << (coordinator.render_paragraph(p) || "")
          end
          parts.join
        end

        def render_fmt_xref(el)
          target = safe_attr(el, :target) || safe_attr(el, :to_attr)
          if target
            locality = nil
            if @semx_eref_source &&
                coordinator.respond_to?(:citation_localities) &&
                coordinator.citation_localities
              locality = coordinator.citation_localities[@semx_eref_source]
            end
            href = xref_href(target, locality: locality)
            content = render_mixed_inline(el)
            return content unless href

            render_liquid("_link.html.liquid", {
                            "attrs" => element_attrs(href: href,
                                                     class: "xref"),
                            "content" => content,
                          })
          else
            render_mixed_inline(el)
          end
        end

        def render_comma(*)
          ", "
        end

        def render_input(el)
          attrs = element_attrs(**form_attributes(el, %i[id name type value disabled readonly checked maxlength minlength]))
          render_liquid("_input.html.liquid", "attrs" => attrs)
        end

        def render_select(el)
          attrs = element_attrs(**form_attributes(el, %i[id name size disabled multiple]))
          content = Array(el.option).map do |option|
            attributes = form_attributes(option, %i[value disabled selected])
            attributes[:selected] = true if el.value && option.value == el.value
            render_liquid("_element.html.liquid", "tag" => "option",
                                                  "extra_attrs" => element_attrs(**attributes),
                                                  "content" => escape_html(option.content))
          end.join
          render_liquid("_element.html.liquid", "tag" => "select",
                                                "extra_attrs" => attrs, "content" => content)
        end

        def render_textarea(el)
          render_liquid("_element.html.liquid", "tag" => "textarea",
                                                "extra_attrs" => element_attrs(**form_attributes(el, %i[id name rows cols])),
                                                "content" => escape_html(el.value))
        end

        def render_label(el)
          content = el.each_mixed_content.map do |child|
            child.is_a?(String) ? escape_html(child) : render_inline_element(child)
          end.join
          render_liquid("_element.html.liquid", "tag" => "label",
                                                "extra_attrs" => element_attrs(for: safe_attr(el, :for_attr)),
                                                "content" => content)
        end

        def form_attributes(el, names)
          names.to_h { |name| [name, safe_attr(el, name)] }
        end

        MATH_ELEMENT_NAMES = [
          "Metanorma::Document::Components::Inline::MathElement",
          "Metanorma::Document::Components::Inline::SemanticMathElement",
          "Metanorma::Document::Components::Inline::RenderedMathElement",
        ].freeze

        def math_element?(element)
          MATH_ELEMENT_NAMES.include?(element.class.name)
        end

        def render_math(el)
          el.to_xml
        end

        def render_asciimath(el)
          text = escape_html(Array(el.text).join)
          render_liquid("_stem_span.html.liquid", {
                          "data_attrs" => "",
                          "text" => text,
                        })
        end

        def render_index(el)
          collect_index_term(el)
          nil
        end

        def render_note_inline(el)
          coordinator.render_note(el)
        end

        def render_bookmark(bookmark, **)
          coordinator.render_bookmark(bookmark, **)
        end

        def render_image(image)
          coordinator.render_image(image)
        end

        def render_noop_inline(*)
          nil
        end

        def render_inline_collections(node)
          parts = []
          texts = node.text
          if texts.is_a?(Array)
            texts.each do |t|
              parts << if t.is_a?(String)
                         escape_html(t)
                       else
                         render_inline_element(t) || ""
                       end
            end
          elsif texts.is_a?(String)
            parts << escape_html(texts)
          end

          # Derive the element-mapped attribute list from the node's own
          # xml_mapping rather than maintaining a parallel hardcoded list.
          # The model is the single source of truth; adding a new inline
          # element type via map_element on the model class is enough.
          node.class.mappings[:xml].elements.each do |rule|
            next if rule.to == :text

            values = safe_attr(node, rule.to)
            next if values.nil?

            Array(values).each do |v|
              parts << (shadowed_stem?(node, v) ? "" : render_inline_element(v) || "")
            end
          end
          parts.join
        end

        def render_semx_content(element, **)
          number = coordinator.kaleidl_autonum(element)
          return escape_html(number) if number

          render_semx_parts(element)
        end

        def render_semx_element(obj)
          if obj.is_a?(Metanorma::Document::Components::Paragraphs::ParagraphBlock)
            coordinator.render_paragraph(obj) || ""
          elsif obj.is_a?(Metanorma::Document::Components::Inline::FmtSourceElement)
            source_span(obj)
          elsif coordinator.block_element?(obj)
            coordinator.render(obj) || ""
          else
            render_inline_element(obj) || ""
          end
        end

        def render_semx_parts(element)
          previous = @semx_eref_source
          @semx_eref_source =
            if safe_attr(element, :element_attr).to_s == "eref"
              safe_attr(element, :source).to_s
            end
          render_semx_parts_content(element)
        ensure
          @semx_eref_source = previous
        end

        def render_semx_parts_content(element)
          parts = []
          display_attrs = %i[text bookmark fmt_xref fmt_eref fmt_origin fmt_link fmt_concept span strong em sup
                             strike underline add del smallcap string_child p semx
                             asciimath math sub_child tt_child br_child tab_child
                             stem_child fmt_stem figure_child formula_child sourcecode_child
                             fn_child refterm fmt_preferred fmt_source ol ul table example_child note_child]
          label_stripped = false

          walked = walk_ordered(element,
                                allow_filter: display_attrs) do |type, obj|
            case type
            when :text
              text = obj
              unless label_stripped
                text = deduplicate_semx_text(text, parts.join)
                label_stripped = true
              end
              parts << escape_html(text)
            when :element
              parts << render_semx_element(obj) unless shadowed_stem?(element, obj)
            end
          end

          unless walked
            display_attrs.each do |attr|
              val = safe_attr(element, attr)
              next if val.nil?

              if val.is_a?(Array)
                val.each do |v|
                  parts << if v.is_a?(Metanorma::Document::Components::Paragraphs::ParagraphBlock)
                             coordinator.render_paragraph(v) || ""
                           else
                             render_inline_element(v) || ""
                           end
                end
              elsif val.is_a?(String)
                parts << escape_html(val)
              else
                parts << (render_inline_element(val) || "")
              end
            end
          end
          parts.join
        end

        def deduplicate_semx_text(semx_text, rendered_so_far)
          first_word = semx_text[/\A\s*(\S+)/, 1]
          return semx_text unless first_word

          tail = rendered_so_far[-200..]
          return semx_text unless tail&.rstrip&.end_with?(first_word)

          semx_text.sub(/\A\s*#{Regexp.escape(first_word)}\s*/, "")
        end

        def render_inline_tag(tag_name, element, **extra_attrs)
          content = render_mixed_inline(element)
          render_liquid("_element.html.liquid", {
                          "tag" => tag_name,
                          "extra_attrs" => element_attrs(**extra_attrs),
                          "content" => content,
                        })
        end

        def render_link(link)
          target = safe_attr(link, :target) || safe_attr(link, :href)
          resolver = coordinator.link_resolver
          member = resolver.member_link(target) if resolver.respond_to?(:member_link)
          resolver&.source_link(target) unless member
          # A link to "#id" is internal, so a site routes it to the page; a
          # file link to another member of the collection goes to its page.
          href = if member
                   member.href
                 elsif target.to_s.start_with?("#")
                   coordinator.internal_href(target.to_s.delete_prefix("#"))
                 else
                   target
                 end
          attrs = element_attrs(href: href, id: safe_attr(link, :id))
          inner = render_mixed_inline(link)
          if inner && !inner.strip.empty?
            render_liquid("_link.html.liquid", {
                            "attrs" => attrs,
                            "content" => inner,
                          })
          else
            display_text = escape_html(target.to_s.delete_prefix("mailto:"))
            render_liquid("_link.html.liquid", {
                            "attrs" => attrs,
                            "display_text" => display_text,
                          })
          end
        end

        def render_xref(xref)
          target = safe_attr(xref, :target) || safe_attr(xref, :to_attr)
          href = xref_href(target)
          attrs = element_attrs(href: href, id: safe_attr(xref, :id))
          content = render_mixed_inline(xref)
          # Cross-references carry no computed labels in this pipeline, so
          # unresolvable targets keep isodoc's literal "[id]" fallback,
          # emitted ahead of the link text like the native presentation.
          text = if content.empty?
                   "[#{escape_html(target.to_s)}]"
                 else
                   "[#{escape_html(target.to_s)}] #{content}"
                 end
          # Without a link the element still carries its id, which other
          # references may point at.
          unless href
            return text if safe_attr(xref, :id).to_s.empty?

            return render_liquid("_inline_span.html.liquid",
                                 "attrs" => element_attrs(id: safe_attr(xref, :id)),
                                 "content" => text)
          end

          render_liquid("_link.html.liquid", {
                          "attrs" => attrs,
                          "content" => text,
                        })
        end

        # Same-page link URL for a cross-reference target. When a site is
        # being built, the site's link resolver gives the URL of the page
        # that holds the target, or nil when there is none (the caller then
        # writes the text without a link).
        def xref_href(target, locality: nil)
          coordinator.internal_href(target, locality: locality)
        end

        def render_eref(eref)
          # A citation is text, not a link; the site only checks its target.
          coordinator.link_resolver&.cite(safe_attr(eref, :bibitemid))
          citeas = safe_attr(eref, :citeas)
          content = render_mixed_inline(eref)
          if !content.empty?
            content
          elsif citeas
            escape_html(citeas)
          end
        end

        # The rendered citation twins (fmt-eref/fmt-origin): the
        # bibliographic reference left as citation text in presentation
        # XML — no URL or bib entry to link to, so native output shows
        # the citation text itself (its citeas when the element is
        # empty).
        def render_fmt_eref(eref)
          render_eref(eref)
        end

        # popup: false renders the marker only (a footnote inside a code
        # listing: the text goes to the footnote list, not into the <pre>).
        def render_fn(fn, popup: true)
          label = footnote_label_text(fn) || safe_attr(fn, :reference)
          return nil unless label

          if (body = coordinator.key_footnote(fn))
            entry = coordinator.footnote_collector.register(
              fn, label_text: footnote_label_text(fn)
            )
            return key_fn_marker(fn, body, entry)
          end

          if (ctx = coordinator.table_fn_context)
            # Table-scoped <fn>: the native render shows the reference
            # letter in the cell and lifts the definition into a visible
            # tfoot block (TableFootnote), not an endnote popup.
            #
            # Several <fn>s may share one definition (same `target`, e.g.
            # the same footnote letter on many cells); they collapse to
            # one tfoot entry. Repeat markers get a unique id suffix.
            number, ref_suffix = table_fn_slot(ctx, fn, label)
            assigns = {
              "attrs" => element_attrs(class: "fn-marker"),
              "reference_id" => "#{ctx[:scope]}-fnref-#{number}#{ref_suffix}",
              "target_id" => "#{ctx[:scope]}-footnote-#{number}",
              "number" => number,
              "label" => escape_html(label.to_s),
              "popup_html" => nil,
            }
            return render_liquid("_fn_marker.html.liquid", assigns)
          end

          fn_id = safe_attr(fn, :id)
          entry = coordinator.footnote_collector.register(
            fn, label_text: footnote_label_text(fn)
          )

          label = entry.fmt_label || entry.reference || label
          popup_html = popup ? fn_content_html(fn) : ""

          assigns = {
            "attrs" => element_attrs(id: entry.references.size == 1 ? fn_id : nil, class: "fn-marker"),
            "reference_id" => entry.references.last,
            "target_id" => "footnote-#{entry.number}",
            "number" => entry.number,
            "label" => escape_html(label.to_s),
            "popup_html" => popup_html.strip.empty? ? nil : popup_html,
          }
          render_liquid("_fn_marker.html.liquid", assigns)
        end

        # A footnote the figure key defines: the marker links to that
        # definition, and the footnote also stays in the footnote list, as
        # the legacy output has it. The list entry links back to this marker.
        def key_fn_marker(fn, body, entry)
          label = body.reference || safe_attr(fn, :reference)
          render_liquid("_fn_marker.html.liquid",
                        "attrs" => element_attrs(class: "fn-marker"),
                        "reference_id" => entry.references.last,
                        "target_id" => body.id,
                        "number" => label,
                        "label" => escape_html(label.to_s),
                        "popup_html" => nil)
        end

        # A footnote body shown in place (a figure key's definition).
        def render_fmt_fn_body(body)
          return "" unless body.semx

          id = element_attrs(id: body.id)
          "<span#{id}>#{render_semx_content(body.semx)}</span>"
        end

        # Assign a table-scoped footnote its tfoot slot. Footnotes sharing a
        # target reuse one slot; repeat markers get a unique id suffix.
        def table_fn_slot(ctx, fn, _label)
          key = Component::FootnoteCollector.identity_key(fn)
          ctx[:keys] ||= []
          index = ctx[:keys].index(key)
          if index.nil?
            ctx[:fns] << fn
            ctx[:keys] << key
            index = ctx[:fns].size - 1
          end
          number = index + 1
          ctx[:uses] ||= Hash.new(0)
          repeat = ctx[:uses][number]
          ctx[:uses][number] += 1
          [number, repeat.zero? ? "" : "-#{repeat + 1}"]
        end

        # The rendered body of a footnote: every block, in the order it was
        # written (bibliography notes carry lists, others carry formulas).
        def fn_content_html(fn)
          popup_parts = fn.blocks.map do |name, block|
            if name == "p"
              render_mixed_inline(block) || ""
            else
              coordinator.render(block) || ""
            end
          end
          popup_parts.concat(fn_source_parts(fn))
          popup_parts.join
        end

        # A footnote's source attribution. A span, since the same body is
        # shown in the inline popup.
        def fn_source_parts(fn)
          Array(safe_attr(fn, :fmt_source)).map { |source| source_span(source) }
        end

        def source_span(source)
          %( <span class="source">#{render_mixed_inline(source)}</span>)
        end

        # The presentation autonum label of a footnote ("19" for
        # <fmt-fn-label><span><sup>19</sup></span></fmt-fn-label>), which
        # native footnotes display instead of a renumbered sequence.
        def footnote_label_text(fn)
          fmt = safe_attr(fn, :fmt_fn_label)
          return nil unless fmt

          text = coordinator.extract_plain_text(fmt).to_s.strip
          text.empty? ? nil : text
        end

        def render_concept(concept)
          render_mixed_inline(concept)
        end

        def render_fmt_stem(fmt_stem)
          semx_items = Array(fmt_stem.semx)
          return nil if semx_items.empty?

          semx = semx_items.first
          math_items = Array(semx.math)
          ascii_items = Array(semx.asciimath)
          ascii_text = ascii_items.map { |a| a.text.to_s.strip }.join

          # An empty <math/> or empty asciimath is not a rendering: the
          # semantic stem stays visible when this returns nil.
          present_math = math_items.reject { |m| Array(m.element_order).empty? }

          # Stems repeat across a standard; an identical AsciiMath source
          # with the same MathML root display attributes has the same
          # markup and data attributes, so cache the whole rendered stem.
          cache_key = fmt_stem_cache_key(present_math, ascii_text)
          cache = (@fmt_stem_html_cache ||= {})
          return cache[cache_key] if cache_key && cache.key?(cache_key)

          html = render_fmt_stem_html(semx, math_items, ascii_items,
                                      ascii_text, present_math)
          cache[cache_key] = html if cache_key && html
          html
        end

        def render_fmt_stem_html(semx, math_items, ascii_items, ascii_text,
                                 present_math)
          source_formats = {}
          source_formats["asciimath"] = ascii_text unless ascii_text.empty?
          data_attrs = ""
          unless source_formats.empty?
            data_attrs = " data-stem-formats='#{escape_html(source_formats.to_json)}'"
          end

          if present_math.any?
            content = present_math.map(&:to_xml).join
            return render_liquid("_math_container.html.liquid", {
                                   "data_attrs" => data_attrs,
                                   "content" => content,
                                 })
          end

          text = escape_html(ascii_text)
          unless text.empty?
            return render_liquid("_stem_span.html.liquid", {
                                   "data_attrs" => data_attrs,
                                   "text" => text,
                                 })
          end

          # maths_just_numeral replaces the MathML of a lone numeral with
          # its formatted value written directly into the semx (e.g. 0x17
          # for 23, with a <sup> when the notation is scientific), so the
          # slice has no <math> or asciimath to render. Render that text;
          # trimming drops any layout whitespace around it.
          return nil unless math_items.empty? && ascii_items.empty?

          formatted = render_semx_content(semx).to_s.strip
          unless formatted.empty?
            return render_liquid("_stem_span.html.liquid", {
                                   "data_attrs" => data_attrs,
                                   "text" => formatted,
                                 })
          end
          nil
        end

        def fmt_stem_cache_key(present_math, ascii_text)
          return if ascii_text.empty? || present_math.size != 1

          math = present_math.first
          [ascii_text, math.display, math.displaystyle, math.mode,
           math.alttext, math.dir]
        end

        # Stem content formats in priority order. Each entry binds an
        # attribute reader on the stem element to the value-render path
        # (raw XML when serializable, escaped text otherwise). Adding a
        # new format = one entry here.
        STEM_FORMATS = [
          { attr: :math, raw_xml: true },
          { attr: :asciimath },
          { attr: :latexmath },
        ].freeze

        def render_stem_content(stem)
          return nil if stem.nil?

          return nil if stem.is_a?(Metanorma::Document::Components::Inline::StemInlineElement) ||
            stem.is_a?(Metanorma::Document::Components::Inline::FmtStemElement)

          unless stem.is_a?(Metanorma::Document::Components::TextElements::StemElement)
            text = coordinator.extract_text_value(stem)
            unless text.empty?
              return render_liquid("_stem_span.html.liquid", {
                                     "data_attrs" => "",
                                     "text" => escape_html(text),
                                   })
            end
            return nil
          end

          STEM_FORMATS.each do |format|
            value = stem.public_send(format[:attr])
            next unless value

            if format[:raw_xml] && value.is_a?(Lutaml::Model::Serializable)
              return value.to_xml
            end

            return render_liquid("_stem_span.html.liquid", {
                                   "data_attrs" => "",
                                   "text" => escape_html(coordinator.extract_text_value(value)),
                                 })
          end
          nil
        end

        def render_inline_element(element, **)
          return nil if element.nil?

          if element.is_a?(String)
            return escape_html(element)
          end

          # A block container nested in a mixed-content position (e.g. a
          # definition list inside a <dd>) has no inline dispatch of its
          # own; fall through to the block registry so it renders instead
          # of being dropped.
          method = coordinator.lookup_dispatch(element.class, :inline_registry) ||
            coordinator.lookup_dispatch(element.class, :render_registry)
          method ||= :render_math if math_element?(element)
          if method
            coordinator.public_send(method, element)
          elsif element.is_a?(Lutaml::Model::Serializable) && element.mixed?
            render_mixed_inline(element)
          end
        end

        def render_mixed_content_in_order(node, skip_classes: nil)
          parts = []
          ElementOrderTraversal.each_mixed_content(node) do |child|
            next if skip_classes&.any? { |klass| child.is_a?(klass) }

            parts << case child
                     when String
                       escape_html(child)
                     else
                       if coordinator.block_element?(child)
                         coordinator.render(child) || ""
                       else
                         shadowed_stem?(node, child) ? "" : render_inline_element(child) || ""
                       end
                     end
          end
          parts.join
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

        def html_class_for_span(xml_class)
          coordinator.html_class_for_span(xml_class)
        end

        def collect_index_term(element)
          coordinator.collect_index_term(element)
        end
      end
    end
  end
end
