require_relative "image"
require_relative "sourcecode"
require_relative "autonum"

module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    def lower2cap(text)
      text.nil? and return text
      x = Moxml.parse("<a>#{text}</a>")
      firsttext = x.at(".//text()[string-length(normalize-space(.))>0]") or
        return text
      /^[[:upper:]][[:upper:]]/.match?(firsttext.text) and return text
      firsttext.replace(firsttext.text.capitalize)
      to_xml(x.root.children)
    end

    def block_delim
      "&#xa0;&#x2014; "
    end

    def formula(docxml)
      docxml.xpath(ns("//formula")).each { |f| formula1(f) }
    end

    def formula1(elem)
      dl = elem.at(ns("./dl")) and dl.replace("<key>#{to_xml(dl)}</key>")
      formula_where(elem.at(ns("./key")))
      lbl = @xrefs.anchor(elem["id"], :label, false) ||
        @xrefs.anchor(elem["original-id"], :label, false)
      lbl.nil? || lbl.empty? or prefix_name(elem, {}, lbl, "name")
    end

    def formula_where(dlist)
      dlist or return
      dlist["class"] = "formula_dl"
      where = dlist.xpath(ns(".//dt")).size > 1 ? @i18n.where : @i18n.where_one
      dlist.previous = "<p keep-with-next='true'>#{where}</p>"
    end

    def example(docxml)
      docxml.xpath(ns("//example")).each { |f| example1(f) }
    end

    def example1(elem)
      n = @xrefs.get[elem["id"]] || @xrefs.get[elem["original-id"]]
      lbl = labelled_autonum(@i18n.example, elem["id"] || elem["original-id"],
                             n&.dig(:label))
      prefix_name(elem, { caption: i18n_delim("example", block_delim) }, lbl,
                  "name")
    end

    def note(docxml)
      docxml.xpath(ns("//note")).each { |f| note1(f) }
    end

    def note_delim(_elem)
      i18n_delim("note", "<tab/>")
    end

    # A units note (the JIS 単位 row: semantic <note type="units">) is a data
    # row, not a labelled note: leave it unnumbered and without a NOTE caption
    # or xref label so renderers can place it as the SDO's unit row.
    def note1(elem)
      elem["type"] == "units" and return
      %w(bibdata bibitem).include?(elem.parent.name) ||
        elem["notag"] == "true" or lbl = note_label(elem)
      caption = prefix_name(elem, { label: note_delim(elem) }, lbl, "name")
      lbl && caption and note_language_labels(elem, caption)
    end

    def note_language_labels(elem, caption)
      languages = elem.xpath(ns("./p[@language]"))
        .map { |p| p["language"] }.uniq - [@lang]
      languages.empty? and return
      caption["language"] = @lang
      languages.reverse_each do |language|
        caption.next = note_language_caption(elem, language)
        caption.next_element["language"] = language
      end
    end

    def note_language_caption(elem, language)
      with_caption_language(language) do
        fmt_caption(note_label(elem), "name", nil, {},
                    { label: note_delim(elem) })
      end
    end

    def note_label(elem)
      n = @xrefs.get[elem["id"]] || @xrefs.get[elem["original-id"]]
      labelled_autonum(@i18n.note, elem["id"] || elem["original-id"],
                       n&.dig(:label))
    end

    def admonition(docxml)
      docxml.xpath(ns("//admonition")).each { |f| admonition1(f) }
    end

    def admonition1(elem)
      lbl = if elem["type"] == "box"
              admonition_label(elem,
                               @xrefs.anchor(elem["id"] || elem["original-id"],
                                             :label, false))
            elsif elem["notag"] == "true" then nil
            elsif elem.at(ns("./name"))
              admonition_icon(elem)
            else admonition_label(elem, nil)
            end
      prefix_name(elem, admonition_options(elem), lbl, "name")
    end

    def admonition_options(elem)
      options = { label: admonition_delim(elem) }
      elem["type"] == "box" and
        options = { caption: i18n_delim("admonition", block_delim) }
      options
    end

    def admonition_label(elem, num)
      lbl = if elem["type"] == "box" then @i18n.box
            else @i18n.labels.dig("admonition", elem["type"])&.upcase
            end
      icon = admonition_icon(elem)
      lbl = (icon || "") + (lbl || "")
      labelled_autonum(lbl, elem["id"] || elem["original-id"], num)
    end

    # The presentation-metadata element is named from the document
    # attribute :presentation-metadata-admonition-icon-{type}:, whose name
    # cannot contain spaces; so spaced admonition types ("safety
    # precautions") address it with spaces replaced by underscores --
    # underscore, not hyphen, to avoid collision with genuinely hyphenated
    # type names. Interpolating the raw type made the XPath invalid and
    # fatal (#760). The i18n lookup keeps the raw type: i18n keys may
    # legitimately contain spaces.
    def admonition_icon(elem)
      type = elem["type"]&.tr(" ", "_")
      icons = (@admonition_icons ||= {}.compare_by_identity)[elem.document] ||= {}
      if icons.key?(type)
        icon = icons[type]
      else
        icon = elem.document
          .at(ns("//presentation-metadata/admonition-icon-#{type}"))&.text
        icons[type] = icon
      end
      icon ||= @i18n.labels.dig("admonition-icon", elem["type"])
      icon and return "<span class='fmt-admonition-icon'>#{icon}</span>"
    end

    def admonition_delim(elem)
      if elem["type"] == "box"
        i18n_delim("admonition", block_delim)
      else
        ""
      end
    end

    def table(docxml)
      table_long_strings_cleanup(docxml)
      docxml.xpath(ns("//table")).each { |f| table1(f) }
    end

    def table1_caption?(elem)
      !labelled_ancestor(elem) &&
        !(elem["unnumbered"] && !elem.at(ns("./name"))) &&
        !%w(fmt-ol fmt-ul).include?(elem.parent.name)
    end

    def table1(elem)
      table_fn(elem)
      table_css(elem)
      table1_caption?(elem) or return
      multilingual_caption(elem) { table_caption(elem) }
      table_continued(elem)
    end

    # A continued table (semantic @continued="true") carries a localized
    # continuation caption alongside its regular caption: the table label
    # plus the localized word "continued", parenthesised per the document
    # language's punctuation. Renderers print it on continuation pages.
    def table_continued(elem)
      elem["continued"] == "true" or return
      fmt = elem.at(ns("./fmt-name")) or return
      label = fmt.at(ns("./span[@class = 'fmt-caption-label']")) or return
      fmt.add_next_sibling("<fmt-continued>#{to_xml(label.children)}" \
                           "#{table_continued_suffix}</fmt-continued>")
    end

    def table_continued_suffix
      punct = @i18n.get["punct"] || {}
      open = punct["open-paren"] || "("
      close = punct["close-paren"] || ")"
      sep = %w(Hans Hant Jpan Kore).include?(@script) ? "" : " "
      "#{sep}#{open}#{@i18n.continued || 'continued'}#{close}"
    end

    def table_caption(elem)
      n = @xrefs.anchor(elem["id"] || elem["original-id"], :label, false)
      # An unnumbered table's caption is its name alone, as for
      # unnumbered figures: no element label, no caption delimiter.
      lbl = if elem["unnumbered"] == "true"
              nil
            else
              labelled_autonum(lower2cap(@i18n.table),
                               elem["id"] || elem["original-id"], n)
            end
      [lbl, { caption: table_delim }]
    end

    TABLE_CSS_ELEMENTS = %w[tr th td table].freeze

    def table_css(elem)
      parser = Metanorma::Presentation::CssBorderParser::BorderParser.new
      descendant_elements(elem, TABLE_CSS_ELEMENTS).each do |n|
        n["style"] or next
        parsed_properties = parser.parse_declaration(n["style"])
        new_style = parser.to_css_string(parsed_properties)
        n["style"] = new_style
      end
    end

    def table_delim
      i18n_delim("table", block_delim)
    end

    NOWRAP_CLASS = "nowrap".freeze

    def table_long_strings_cleanup(docxml)
      @break_up_urls_in_tables or return
      docxml.xpath(ns("//td | //th")).each do |d|
        d.traverse do |n|
          n.text? or next
          next if table_cell_nowrap?(n)
          ret = Metanorma::Utils::break_up_long_str(n.text)
          n.content = ret
        end
      end
    end

    # Text wrapped in the nowrap semantic role (AsciiDoc
    # +span:nowrap[...]+) is atomic: do not insert break opportunities
    # inside it.
    def table_cell_nowrap?(node)
      parent = node.parent
      while parent
        cls = parent["class"]
        cls && cls.split.include?(NOWRAP_CLASS) and return true
        break if parent.name == "td" || parent.name == "th"
        parent = parent.parent
      end
      false
    end

    def amend(docxml)
      docxml.xpath(ns("//amend")).each { |f| amend1(f) }
    end

    def amend1(elem)
      ret = semx_fmt_dup(elem)
      ret.xpath(ns("./locality | ./localityStack | .//autonumber | " \
                   "./classification | ./contributor | ./fmt-name | " \
                   "./fmt-xref-label")).each(&:remove)
      amend_newcontent(ret)
      ret.xpath(ns("./description")).each { |a| a.replace(a.children) }
      elem.next = ret
    end

    def amend_newcontent(elem)
      elem.xpath(ns(".//newcontent")).each do |a|
        a.name = "quote"
        a["type"] = "newcontent"
        a.xpath(ns("./clause")).reverse_each do |c|
          amend_subclause(c, 1)
          a.next = c
        end
      end
      elem.xpath(ns("./quote[not(*) and normalize-space(.) = '']"))
        .each(&:remove)
    end

    def amend_subclause(clause, depth)
      amend_subclause_title(clause, depth)
      clause.name = depth == 1 ? "quote" : "quote" # "div"
      clause["type"] = "newcontent"
      clause.xpath(ns("./clause")).each { |c| amend_subclause(c, depth + 1) }
    end

    def amend_subclause_title(clause, _depth)
      if clause["type"] == "annex"
        annex1(clause)
      else
        clause1(clause) # insert title prefix
      end
      clause.xpath(ns("./title | ./variant-title")).each(&:remove)
      t = clause.at(ns("./fmt-title")) or return
      t.name = "p"
      t["type"] = "floating-title"
      # t["depth"] ||= depth || "1"
    end

    def quote(docxml)
      docxml.xpath(ns("//quote")).each { |f| quote1(f) }
    end

    def quote1(elem)
      author = elem.at(ns("./author"))
      source = elem.at(ns("./source"))
      author.nil? && source.nil? and return
      p = quote_attribution(author, source, elem)
      elem << "<attribution><p>#{l10n p}</p></attribution>"
    end

    # e["deleteme"]: duplicate of source, will be duplicated in fmt-eref,
    # need to delete after
    def quote_attribution(author, source, elem)
      p = "&#x2014; "
      p += to_xml(semx_fmt_dup(author)) if author
      p += ", " if author && source
      source or return p
      p + to_xml(quote_source(source, elem))
    end

    def quote_source(source, _elem)
      s = semx_fmt_dup(source)
      # in the document of s: an element of another one would be copied
      e = s.document.create_element("eref")
      e << s.children
      s << e
      source.attributes.each do |a|
        name, value = a.is_a?(Array) ? [a[0], a[1].value] : [a.name, a.value]
        e[name] = value
      end
      e["deleteme"] = "true"
      s
    end
  end
end
end
