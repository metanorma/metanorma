require "date"
require "htmlentities"

module Metanorma
  module Standoc
    module Block
      def para_cleanup(xmldoc)
        ["//p[not(ancestor::bibdata)]", "//ol[not(ancestor::bibdata)]",
         "//ul[not(ancestor::bibdata)]", "//quote[not(ancestor::bibdata)]",
         "//dl[not(ancestor::bibdata)]",
         "//note[not(ancestor::bibitem or " \
         "ancestor::table or ancestor::bibdata)]"].each do |w|
          inject_id(xmldoc, w)
        end
        xmldoc.xpath("//p[not(text()) and not(node())]").each(&:remove)
      end

      def inject_id(xmldoc, path)
        xmldoc.xpath(path).each do |x|
          x["id"] or add_id(x)
        end
      end

      # Wrap each keyed element in a key node in place. The element is moved,
      # not serialized and reparsed, which keeps a nested keyed element in the
      # tree for its own turn (the reparse replaced the outer element, leaving
      # the inner node detached and unwrapped).
      def key_cleanup(xmldoc)
        xmldoc.xpath("//*[@key = 'true']").each do |x|
          x.delete("key")
          key = x.document.create_element("key")
          x.add_previous_sibling(key)
          key.add_child(x)
        end
        key_concatenate(xmldoc)
        xmldoc.xpath("//key//key").each { |x| x.replace(x.children) }
      end

      def key_concatenate(xmldoc)
        xmldoc.xpath("//key").each do |x|
          while x.next_element&.name == "key"
            x << x.next_element.remove.children
          end
        end
      end

      # include where definition list inside stem block
      def formula_cleanup(formula)
        formula_cleanup_where1(formula)
        formula_cleanup_where2(formula)
      end

      def formula_cleanup_where1(formula)
        q = "//formula/following-sibling::*[1][self::key]"
        formula.xpath(q).each do |s|
          s.previous_element << s.remove
        end
      end

      def formula_cleanup_where2(formula)
        text_key_extract(formula, "formula", "where")
      end

      def text_key_extract(elem, tag, keywd)
        q = "//#{tag}/following-sibling::*[1][self::p]"
        elem.xpath(q).each do |s|
          if s.text =~ /^\s*#{keywd}[^a-z]*$/i && s&.next_element&.name == "dl"
            s.previous_element << "<key>#{to_xml(s.next_element.remove)}</key>"
            s.remove
          end
        end
      end

      def figure_dl_cleanup1(xmldoc)
        q = "//figure/following-sibling::*[self::key]"
        q1 = "//figure/figure/following-sibling::*[self::key]"
        (xmldoc.xpath(q) - xmldoc.xpath(q1)).each do |s|
          s.previous_element << s.remove
        end
      end

      # include key definition list inside figure
      def figure_dl_cleanup2(xmldoc)
        text_key_extract(xmldoc, "figure", "key")
      end

      # examples containing only figures become subfigures of figures
      def subfigure_cleanup(xmldoc)
        xmldoc.xpath("//example[figure]").each do |e|
          e.elements.reject do |m|
            %w(name figure index note key).include?(m.name)
          end.empty? or next
          e.name = "figure"
        end
        xmldoc.xpath("//example/note[@units-attribute]").each(&:remove)
      end

      def single_subfigure_cleanup(xmldoc)
        xmldoc.xpath("//figure[figure]").each do |e|
          s = e.xpath("./figure")
          (s.size == 1 && !s[0].at("./note[@units-attribute]")) or next
          s[0].replace(s[0].children)
        end
      end

      def figure_table_cleanup(xmldoc)
        xmldoc.xpath("//figure").each do |f|
          t = f.at("./table") or next
          t["plain"] = true
          t.xpath(".//td | .//th").each do |d|
            d["align"] = "center"
            d["valign"] = "bottom"
          end
          t.xpath("./note[not(@units-attribute)] | ./footnote | " \
                  "./dl | ./source")
            .each { |n| f << n }
        end
      end

      def figure_cleanup(xmldoc)
        figure_table_cleanup(xmldoc)
        figure_footnote_cleanup(xmldoc)
        subfigure_cleanup(xmldoc)
        figure_dl_cleanup1(xmldoc)
        figure_dl_cleanup2(xmldoc)
        single_subfigure_cleanup(xmldoc)
      end

      ELEMS_ALLOW_NOTES = %w[p formula ul ol dl figure].freeze

      # if a note is at the end of a section, it is left alone
      # if a note is followed by a non-note block,
      # it is moved inside its preceding block if it is not delimited
      # (so there was no way of making that block include the note)
      def note_cleanup(xmldoc)
        xmldoc.xpath("//note[not(@units-attribute)]").each do |n|
          n["keep-separate"] == "true" || !n.ancestors("table").empty? and next
          prev = n.previous_element or next
          n.parent = prev if ELEMS_ALLOW_NOTES.include? prev.name
        end
        xmldoc.xpath("//note[@keep-separate] | " \
                     "//termnote[@keep-separate]").each do |n|
          n.delete("keep-separate")
        end
        units_note_cleanup(xmldoc)
      end

      def units_note_cleanup(xmldoc)
        # Keys and footnotes can be attached after the converter emits notes.
        xmldoc.xpath("//note[@units-attribute]").each do |note|
          block = note.parent
          first = block.at("./note[not(@units-attribute)] | ./source")
          note.remove
          first ? first.add_previous_sibling(note) : block.add_child(note)
          note.delete("units-attribute")
        end
      end

      def link_callouts_to_annotations(callouts, annotations)
        callouts.each_with_index do |c, i|
          add_id(annotations[i])
          annotations[i]["anchor"] = annotations[i]["id"]
          c["target"] = annotations[i]["id"]
        end
      end

      def align_callouts_to_annotations(xmldoc)
        xmldoc.xpath("//sourcecode").each do |x|
          callouts = x.xpath("./body/callout")
          annotations = x.xpath("./callout-annotation")
          callouts.size == annotations.size and
            link_callouts_to_annotations(callouts, annotations)
        end
      end

      def merge_annotations_into_sourcecode(xmldoc)
        xmldoc.xpath("//sourcecode").each do |x|
          while x.next_element&.name == "callout-annotation"
            x.next_element.parent = x
          end
        end
      end

      def callout_cleanup(xmldoc)
        merge_annotations_into_sourcecode(xmldoc)
        align_callouts_to_annotations(xmldoc)
      end

      # State threaded through {{{ ... }}} sourcecode-markup processing.
      # open: inside a span; inline: that span opened in the current text node
      # (so its content is convertible, not merely delimiter-stripped);
      # buf: the open span's content so far; out: the rebuilt node content.
      SourcecodeMarkup = Struct.new(:open, :inline, :buf, :out, :node)

      # {{{ ... }}} injects Asciidoc markup into otherwise-verbatim sourcecode.
      # A span's delimiters can be split across separate text nodes by an
      # element that subs="macros" injected between them (e.g. an inline
      # image), so we walk the sourcecode's text nodes in order and carry the
      # open state across them, rather than processing each node in isolation.
      def sourcecode_cleanup(xmldoc)
        xmldoc.xpath("//sourcecode").each do |x|
          open = x.xpath(".//text()")
            .inject(false) { |acc, node| sourcecode_markup(node, acc) }
          open and @log.add("STANDOC_65", x, params: [@sourcecode_markup_start])
        end
      end

      def safe_noko(text, doc)
        Nokogiri::XML::Text.new(text, doc).to_xml(
          encoding: "US-ASCII",
          save_with: Nokogiri::XML::Node::SaveOptions::NO_DECLARATION,
        )
      end

      # @return [Boolean] whether a {{{ span is still open after this node
      def sourcecode_markup(node, open)
        open || sourcecode_markup?(node.text) or return open
        state = SourcecodeMarkup.new(open, false, [], [], node)
        sourcecode_markup_split(node.text)
          .each { |tok| sourcecode_markup_token(tok, state) }
        sourcecode_markup_flush(state)
        state.open
      end

      def sourcecode_markup_flush(state)
        state.open and
          state.out << safe_noko(state.buf.join, state.node.document)
        state.node.replace(state.out.join)
      end

      def sourcecode_markup?(text)
        text.include?(@sourcecode_markup_start) ||
          text.include?(@sourcecode_markup_end)
      end

      def sourcecode_markup_split(text)
        text.split(/(#{Regexp.escape(@sourcecode_markup_start)}|
                     #{Regexp.escape(@sourcecode_markup_end)})/x)
      end

      def sourcecode_markup_token(tok, state)
        case tok
        when @sourcecode_markup_start then sourcecode_markup_open(state)
        when @sourcecode_markup_end then sourcecode_markup_close(state)
        else sourcecode_markup_content(tok, state)
        end
      end

      # a nested {{{ is improper nesting: STANDOC_61 is fatal
      def sourcecode_markup_open(state)
        state.open and
          return @log.add("STANDOC_61", state.node, params: [state.node.text])
        state.open = state.inline = true
      end

      def sourcecode_markup_close(state)
        state.open or return sourcecode_markup_stray(state)
        state.out << sourcecode_markup_closed(state)
        state.open = state.inline = false
        state.buf = []
      end

      # a stray }}} with no opener is left as literal text
      def sourcecode_markup_stray(state)
        state.out << safe_noko(@sourcecode_markup_end, state.node.document)
      end

      # a span closed within one node is converted; one split across nodes
      # (already holding a processed element) is delimiter-stripped only
      def sourcecode_markup_closed(state)
        state.inline and return sourcecode_markup_convert(state.buf.join)
        safe_noko(state.buf.join, state.node.document)
      end

      def sourcecode_markup_content(tok, state)
        state.open and return state.buf << tok
        state.out << safe_noko(tok, state.node.document)
      end

      def sourcecode_markup_convert(span)
        @conv.isolated_asciidoctor_convert(
          "{blank} #{span}", doctype: :inline,
                             backend: @conv.backend&.to_sym || :standoc
        ).strip
      end

      def form_cleanup(xmldoc)
        xmldoc.xpath("//select").each do |s|
          while s.next_element&.name == "option"
            s << s.next_element
          end
        end
      end

      def ol_cleanup(doc)
        merge_adjacent_lists(doc)
        doc.xpath("//ol[@explicit-type]").each do |x|
          x.delete("explicit-type")
          @log.add("STANDOC_14", x, display: false)
        end
      end

      # A line comment or a conditional directive flanked by blank lines
      # ends an AsciiDoc list: the comment is dropped, and the blank lines
      # leave adjacent same-type lists with nothing between them. The
      # rendered artifact restarts list numbering at the second fragment,
      # and downstream clause checks (one list per clause, list preceded
      # by colon or full stop) fire on the fragments. Merge the fragments:
      # explicit restarts (start attributes), anchored lists and
      # differently typed ordered lists are left alone.
      def merge_adjacent_lists(doc)
        loop do
          merged = false
          doc.xpath("//ol | //ul").each do |list|
            nxt = list.next_element
            next unless mergeable_lists?(list, nxt)

            nxt.children.each { |c| list << c }
            nxt.remove
            @log.add("STANDOC_67", list, display: false)
            merged = true
          end
          break unless merged
        end
      end

      def mergeable_lists?(list, nxt)
        !list.parent.nil? && !nxt.nil? && nxt.name == list.name &&
          mergeable_types?(list, nxt) && mergeable_attrs?(nxt)
      end

      def mergeable_types?(list, nxt)
        list.name == "ul" || list_style(list) == list_style(nxt)
      end

      # Flavours may drop the type attribute from the list (ISO does, via
      # ol_attrs), leaving the style the author set only in explicit-type.
      # That attribute is still present here: it is removed after merging.
      def list_style(list)
        list["type"] || list["explicit-type"] || "arabic"
      end

      # The first fragment keeps its identity through the merge. The
      # second must not carry a restart (start) or a user anchor: every
      # block gets a generated id (underscore-prefixed), those are fine
      # to drop.
      def mergeable_attrs?(list)
        list["start"].nil? &&
          (list["id"].nil? || list["id"].start_with?("_"))
      end

      def blocksource_cleanup(xmldoc)
        xmldoc.xpath("//figure//source | //table//source").each do |s|
          s.delete("type")
        end
      end

      def unnumbered_blocks_cleanup(xmldoc)
        @blockunnumbered&.each do |b|
          xmldoc.xpath("//#{b}").each do |e|
            /^[^_]/.match?(e["anchor"]) and e["unnumbered"] = "false"
            e["unnumbered"] ||= "true"
          end
        end
      end
    end
  end
end
