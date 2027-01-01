module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    def prefix_name(node, delims, label, elem, fmt_xref_label: true)
      sem_xml_descendant?(node) and return
      name = primary_caption_name(node, elem)
      label, delims = prefix_name_defaults(node, delims, label, elem, name)
      name, ins, ids, number = prefix_name_prep(node, elem, name)
      fmt_xref_label and ins.next = fmt_xref_label(label, number, ids)
      # autonum can be empty, e.g single note in clause: "NOTE []"
      number and node["autonum"] = number.gsub(/<[^>]+>/, "")
      !child_element(node, "fmt-#{elem}") &&
        (c = fmt_caption(label, elem, name, ids, delims)) and ins.next = c
      prefix_name_postprocess(node, elem, name)
    end

    def primary_caption_name(node, elem)
      names = child_elements(node, elem)
      %w(figure table).include?(node.name) && names.size > 1 and
        return names.find { |n| n["language"] == @lang } || names.first
      names.first
    end

    def multilingual_caption(node)
      sem_xml_descendant?(node) and return
      label, delims = yield
      caption = prefix_name(node, delims, label, "name")
      names = translated_caption_names(node, caption)
      names.each do |name|
        caption = with_caption_language(name["language"]) do
          translated_caption(node, name, caption, yield)
        end
      end
    end

    def translated_caption_names(node, caption)
      names = child_elements(node, "name").select { |n| n["language"] }
      (names.size > 1 && caption) or return []
      primary = primary_caption_name(node, "name")
      caption["language"] = primary["language"]
      names.reject { |n| n["language"] == primary["language"] }
        .uniq { |n| n["language"] }
    end

    def with_caption_language(language)
      saved = [@lang, @script, @locale, @i18n]
      caption_language_init(language)
      yield
    ensure
      @lang, @script, @locale, @i18n = saved
    end

    def caption_language_init(language)
      @lang = language
      @script = ::Metanorma::Utils.default_script(@lang)
      @locale = nil
      i18n_init(@lang, @script, nil, {})
    end

    def translated_caption(node, name, previous, caption_parts)
      label, delims = caption_parts
      ids = prefix_name_labels(node, "name", name)
      name["id"] = ids[:name]
      caption = fmt_caption(label, "name", name, ids, delims)
      caption or return previous
      previous.next = caption
      translated_caption_postprocess(node, name, previous.next_element)
    end

    def translated_caption_postprocess(node, name, caption)
      caption["language"] = name["language"]
      strip_duplicate_ids(node, name, caption)
      caption
    end

    def prefix_name_defaults(node, delims, label, elem, name = nil)
      label&.empty? and label = nil
      node["unnumbered"] == "true" && !(name || child_element(node, elem)) &&
        node.name != "admonition" and label = nil
      # do not caption unnumbered uncaptioned blocks, other than admonitions
      delims.nil? and delims = {}
      [label, delims]
    end

    def prefix_name_prep(node, elem, name = nil)
      name ||= primary_caption_name(node, elem)
      lbls = prefix_name_labels(node, elem, name)
      name and name["id"] = lbls[:name]
      ins = name
      unless ins
        ins = node.document.create_element("sentinel")
        node.add_first_child(ins)
      end
      node["unnumbered"] or
        number = @xrefs.anchor(node["id"], :value, false)&.strip
      [name, ins, lbls, number]
    end

    # the minted id addresses the name element when it exists; when it
    # does not, the id goes unused, but a mint still takes place, so
    # that mint ordering is stable regardless of document shape
    def prefix_name_labels(node, elem, name)
      if name
        id = minted_id(Metanorma::Utils.contenthash(name), shaped: true)
      else
        id = minted_id("#{elem}\t#{node['id']}")
      end
      { elem: node["id"], name: id }
    end

    def prefix_name_postprocess(node, elem, name = nil)
      child_element(node, "sentinel")&.remove
      fmt = child_element(node, "fmt-#{elem}")
      name ||= primary_caption_name(node, elem)
      strip_duplicate_ids(node, name, fmt)
      fmt
    end

    def transfer_id(old, new)
      old["id"] or return
      new["id"] = old["id"]
      old["original-id"] = old["id"]
      old.delete("id")
    end

    # An `id` attribute and an `<index>` element (any prefix) in serialized
    # markup. Serialized text escapes `<`, so an `<index` tag cannot be
    # missed; a text shape that matches only runs a query that finds
    # nothing.
    MARKUP_ID = /(?:^|\s)id="([^"]*)"/.freeze
    MARKUP_INDEX_ELEMENT = /<(?:[A-Za-z0-9_.-]+:)?index[\s>\/]/.freeze
    private_constant :MARKUP_ID, :MARKUP_INDEX_ELEMENT

    def semx_fmt_dup(elem)
      add_id(elem)
      # Duplicate through the document's own DOM when the element shares
      # the document's default namespace: an empty element becomes an empty
      # semx wrapper, and an element with content gets its children deep
      # copied instead of serialised to markup and re-parsed as a fragment.
      ns = elem.namespace&.href
      if ns && ns == (@semx_default_ns ||= elem.document.root&.namespace&.href)
        new = elem.document.create_element("semx")
        new["element"] = elem.name
        new["source"] = (elem["original-id"] || elem["id"]).to_s
        return new if elem.children.empty?

        elem.children.each { |c| new.add_child(c.dup) }
        strip_duplicate_ids(nil, elem, new)
        return new
      end
      # Built inside the element's own document. Parsing a fresh document
      # per duplicate (a new Moxml context and Leptris document per call,
      # then adopted into the tree and pinned through its context's
      # wrapper registry) was where the presentation stage's memory went:
      # millions of wrappers pinned by thousands of once-used contexts.
      markup = to_xml(elem.children)
      new = elem.parse_markup_fragment(<<~XML).first
        <semx xmlns='#{elem.namespace.href}' element='#{elem.name}' source='#{elem['original-id'] || elem['id']}'>#{markup}</semx>
      XML
      strip_duplicate_ids(nil, elem, new, markup: markup)
      new
    end

    def gather_all_ids(elem)
      descendant_elements_with_id(elem).each_with_object({}) do |i, m|
        m[i["id"]] = true
      end
    end

    # Descendant traversal by hand rather than a descendant XPath query:
    # the native XPath engine rebuilds its element index after every node
    # creation, and these run for every captioned clause and every
    # duplicate title (prefix_name, semx_fmt_dup).
    def descendant_elements_with_id(elem)
      out = []
      each_descendant(elem) do |n|
        out << n if n.element? && n["id"]
      end
      out
    end

    def descendant_elements_named(elem, name)
      descendant_elements(elem, name)
    end

    # remove ids duplicated between sem_title and pres_title
    # index terms are assumed transferred to pres_title from sem_title
    #
    # +markup+ is the serialized children of +sem_title+ when the caller
    # has them (semx_fmt_dup): the duplicate's ids and the index elements
    # are read off that string instead of running descendant XPath queries
    # on every duplicate (42k semx duplicates in the PDF Reference).
    def strip_duplicate_ids(_node, sem_title, pres_title, markup: nil)
      (sem_title && pres_title) or return
      ids = markup ? markup_ids(markup) : gather_all_ids(pres_title)
      unless ids.empty?
        descendant_elements_with_id(sem_title).each do |x|
          ids.key?(x["id"]) or next
          x["original-id"] = x["id"]
          x.delete("id")
        end
      end
      return if markup && !MARKUP_INDEX_ELEMENT.match?(markup)

      descendant_elements_named(sem_title, "index").each(&:remove)
    end

    def markup_ids(markup)
      markup.scan(MARKUP_ID).each_with_object({}) do |match, ids|
        ids[match[0]] = true
      end
    end

    def semx(node, label, element = "autonum")
      label = label.to_s
      id = node["id"] || node[:id] || node["original-id"]
      scan = 0
      while (start = label.index("<semx element='", scan))
        quote = label.index("'", start + 15)
        if quote && quote > start + 15 &&
            label.index(" source='#{id}'", quote + 1) == quote + 1
          return label
        end
        scan = start + 15
      end
      l = stripsemx(label)
      %(<semx element='#{element}' source='#{id}'>#{l}</semx>)
    end

    def autonum(id, num)
      num.include?("<semx") and return num # already contains markup
      "<semx element='autonum' source='#{id}'>#{num}</semx>"
    end

    def semx_orig(node, orig = nil)
      orig ||= node.parent.parent
      return nil unless orig

      id = node["source"].to_s
      orig.each_node do |n|
        return n if n.element? && n["id"].to_s == id
      end
      nil
    end

    def labelled_autonum(label, id, num)
      elem = "<span class='fmt-element-name'>#{label}</span>"
      num.blank? and return elem
      l10n("#{elem} #{autonum(id, num)}")
    end

    def fmt_xref_label(label, _number, ids)
      label or return ""
      x = @xrefs.anchor(ids[:elem], :xref, false) or return ""
      ret = "<fmt-xref-label>#{x}</fmt-xref-label>"
      container = @xrefs.anchor(ids[:elem], :container, false)
      y = prefix_container_fmt_xref_label(container, x)
      y != x and
        ret += "<fmt-xref-label container='#{container}'>#{y}</fmt-xref-label>"
      ret
    end

    def prefix_container_fmt_xref_label(container, xref)
      container or return xref
      container_container = prefix_container_container(container)
      container_xref = @xrefs.anchor(container, :xref, false)
      container_label =
        prefix_container_fmt_xref_label(container_container, container_xref)
      l10n(connectives_spans(@i18n.nested_xref
        .sub("%1", "<span class='fmt-xref-container'>#{esc container_label}</span>")
        .sub("%2", xref || "[Unknown]")))
    end

    def prefix_container_container(container)
      container_container = @xrefs.anchor(container, :container, false)
      container_container == container and return nil
      if @xrefs.anchor(container, :type) == "bibitem"
        p = @bibitem_lookup[container].parent
        p and container_container ||= p["id"]
      end
      container_container
    end

    # detect whether string which may contain XML markup is empty
    def empty_xml?(str)
      str.blank? and return true
      # verbatim text parses to itself: emptiness is just whitespace
      fragment_verbatim_text?(str) and return str.strip.empty?
      # Tags carry no text; without an entity reference the remaining
      # character data decides emptiness exactly as the parse would.
      text = str.gsub(/<[^>]*>/, "")
      return text.strip.empty? unless text.include?("&")

      Moxml::DocumentFragment.parse(str).to_str.strip.empty?
    end

    # Remove ".blank?" tests if want empty delim placeholders for manipulation
    def fmt_caption(label, elem, name, ids, delims)
      label = fmt_caption_label_wrap(label)
      c = fmt_caption2(label, elem, name, ids, delims)
      empty_xml?(c) and return
      !delims[:label].blank? and
        f = "<span class='fmt-label-delim'>#{delims[:label]}</span>"
      "<fmt-#{elem}>#{c}#{f}</fmt-#{elem}>"
    end

    def fmt_caption_label_wrap(label)
      empty_xml?(label) ||
        %r{<span class=['"]fmt-caption-label['"]}.match?(label) or
        label = "<span class='fmt-caption-label'>#{label}</span>"
      label
    end

    def fmt_caption2(label, elem, name, ids, delims)
      if name && !name.children.empty?
        empty_xml?(label) or
          d = "<span class='fmt-caption-delim'>#{delims[:caption]}</span>"
        attr = " element='#{elem}' source='#{ids[:name]}'"
        "#{label}#{d}<semx #{attr}>#{to_xml(name.children)}</semx>"
      elsif label then label
      end
    end

    def esc(text)
      text.nil? || text.empty? and return text
      "<esc>#{text}</esc>"
    end

    # do not change to Presentation XML rendering
    # this is sensitive to ordering of Presentation XML processing:
    # blocks > terms > inline
    TERM_ANCESTORS = %w[preferred admitted deprecated related definition
                        source].each_with_object({}) do |name, hash|
      hash[name] = true
    end.freeze
    INLINE_ANCESTORS = %w[xref eref origin link name title newcontent]
                       .each_with_object({}) do |name, hash|
      hash[name] = true
    end.freeze
    PROVISION_ANCESTORS = %w[requirement recommendation permission]
                          .each_with_object({}) do |name, hash|
      hash[name] = true
    end.freeze
    def sem_xml_descendant?(node)
      terms = false
      inline = false
      bibitem = false
      formatted = false
      provision = false
      fmt_provision = false
      current = node.parent
      while current.is_a?(Moxml::Element)
        name = current.name
        terms = true if TERM_ANCESTORS[name]
        inline = true if INLINE_ANCESTORS[name]
        bibitem = true if name == "bibitem"
        formatted = true if name == "formattedref" || name == "biblio-tag"
        provision = true if PROVISION_ANCESTORS[name]
        fmt_provision = true if name == "fmt-provision"
        current = current.parent
      end
      return true if inline
      return true if bibitem && !formatted
      return false if block?(node)

      terms || (provision && !fmt_provision)
    end

    # keep Presentation XML blocks within provisions,
    # they are processed separately
    # into distinct Presentation XML fmt-provision later
    def sem_xml_descendant_provision?(node, ancestor_names)
      block?(node) and return false
      (ancestor_names & %w[requirement recommendation permission]).any? &&
        !ancestor_names.include?("fmt-provision")
    end

    def sem_xml_descendant_bibitem?(_node, ancestor_names)
      ancestor_names.include?("bibitem") &&
        %w[formattedref biblio-tag].none? do |name|
          ancestor_names.include?(name)
        end
    end

    def sem_xml_descendant_inline?(_node, ancestor_names)
      %w[xref eref origin link name title newcontent]
        .any? do |name|
        ancestor_names.include?(name)
      end and return true
    end

    # keep Presentation XML blocks within designations,
    # they are processed separately
    # into distinct Presentation XML fmt-* designations later
    def sem_xml_descendant_terms?(node, ancestor_names)
      block?(node) and return false
      %w[preferred admitted deprecated related definition source]
        .any? do |name|
        ancestor_names.include?(name)
      end
    end

    def block?(node)
      %w(figure table note example termnote termexample formula sourcecode
         admonition ul ol dl quote permission requirement recommendation)
        .include?(node.name)
    end
  end
end
end
