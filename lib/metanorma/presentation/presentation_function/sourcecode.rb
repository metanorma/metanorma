module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    def callouts(elem)
      descendant_elements(elem, "callout").each do |c|
        @callouts[c["target"]] = to_xml(c.children)
      end
    end

    def sourcecode(docxml)
      @callouts = {}
      (docxml.xpath(ns("//sourcecode")) -
       docxml.xpath(ns("//metanorma-extension//sourcecode")))
        .each do |f|
        sourcecode1(f)
      end
    end

    def sourcecode1(elem)
      ret1 = semx_fmt_dup(elem)
      if (b = first_descendant_element(ret1, "body"))
        # Remove formatting whitespace *preceding* the body (e.g. the newlines
        # standoc emits around a <name> with inline markup). Once the body is
        # unwrapped and the name removed, such stray whitespace would be lexed
        # as leading blank lines of code. Whitespace after the body and the
        # verbatim body content itself are untouched, so genuine code
        # indentation is preserved.
        b.parent.children.each do |c|
          c == b and break
          c.text? && c.text.strip.empty? and c.remove
        end
        b.replace(b.children)
      end
      source_label(elem)
      callouts(elem)
      annotations(elem, ret1)
      fmt_sourcecode(elem, ret1)
    end

    def fmt_sourcecode(elem, ret1)
      ret = elem.document.create_element("fmt-#{elem.name}")
      elem.attributes.each do |a|
        name, value = a.is_a?(Array) ? [a[0], a[1].value] : [a.name, a.value]
        name != "id" and ret[name] = value
      end
      ret1.xpath(ns("./name")).each(&:remove)
      ret << ret1.children
      elem << ret
    end

    def annotations(elem, fmt_elem)
      elem.at(ns("./callout-annotation")) or return
      ret = ""
      elem.xpath(ns("./callout-annotation")).each do |a|
        id = a["original-id"]
        dd = semx_fmt_dup(a)
        dd["source"] = a["id"]
        ret += <<~OUT
          <dt id='#{id}'><span class='c'>#{@callouts[id]}</span></dt>
          <dd>#{to_xml dd}</dd>
        OUT
      end
      fmt_elem.xpath(ns("./callout-annotation")).each(&:remove)
      fmt_elem << "<dl><name>#{@i18n.key}</name>#{ret}</dl>"
    end

    def source_label(elem)
      if !labelled_ancestor(elem) && # do not number if labelled_ancestor
          lbl = @xrefs.anchor(elem["id"], :label, false)
        s = labelled_autonum(lower2cap(@i18n.figure), elem["id"], lbl)&.strip
      end
      prefix_name(elem, { caption: i18n_delim("sourcecode", block_delim) }, s,
                  "name")
    end
  end
end
end
