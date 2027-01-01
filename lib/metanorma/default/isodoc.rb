
module Metanorma
  class Requirements
    class Default
      def l10n(text)
        @i18n.l10n(text)
      end

      def semx_fmt_dup(elem)
        @isodoc.semx_fmt_dup(elem)
      end

      def recommendation_label(elem, type, xrefs)
        label, title = recommendation_labels(elem)
        type = "<span class='fmt-element-name'>#{type}</span>"
        num = xrefs.anchor(elem["id"], :label, false)
        num &&= "<semx element='autonum' source='#{elem['id']}'>#{num}</semx>"
        ret = num
        ret&.include?("<span class='fmt-element-name'>") or
          ret = "#{type} #{num}".strip
        label || title and
          ret += recommendation_label_add(elem, label, title)
        ret
      end

      def recommendation_label_add(elem, label, title)
        r = recommendation_label_caption_delim
        label and
          r += "<semx element='identifier' source='#{elem['id']}'>#{label}</semx>"
        label && title and r += ". "
        title and
          r += "<semx element='title' source='#{elem['id']}'>#{title}</semx>"
        r
      end

      def recommendation_label_caption_delim
        "<span class='fmt-caption-delim'>:<br/></span>"
      end

      def reqt_metadata_node?(node)
        %w(identifier title subject classification tag value
           inherit name fmt-name fmt-xref-label fmt-title).include? node.name
      end

      def requirement_render1(node)
        case node["render"]
        when "inline" then requirement_render1_inline(node)
        else requirement_render1_default(node)
        end
      end

      def requirement_render1_inline(node)
        out = recommendation_base(node, "fmt-provision")
        lbl, body = requirement_render1_inline_prep(node)
        if ins = body&.at(ns(".//p"))
          ins.children.first.previous = lbl
          out << body
        else
          lbl and out << lbl
          body and out << body
        end
        requirement_presentation(node, out)
      end

      def requirement_render1_inline_prep(node)
        ident = node.at(ns("./identifier")) and
          lbl = "[#{to_xml(semx_fmt_dup(ident))}] "
        body =  node.at(ns("./title | ./specification | ./description"))
        body &&= semx_fmt_dup(body)
        [lbl, body]
      end

      def requirement_render1_default(node)
        out = recommendation_base(node, "fmt-provision")
        ins = recommendation_header(node, out)
        ins = recommendation_attributes(node, ins)
        node.elements.reject do |n|
          reqt_metadata_node?(n)
        end.each { |n| ins = requirement_component_parse(n, ins) }
        requirement_presentation(node, out)
      end

      def requirement_presentation(node, out)
        out.default_namespace = node.namespace.href
        node.xpath(ns("./*//fmt-name | ./*//fmt-xref-label")).each(&:remove)
        node.xpath(ns(".//fmt-sourcecode")).each(&:remove)
        ret = node.dup
        ret << out
        ret
      end

      def recommendation_header(_node, out)
        out
      end

      # Attributes identifying the provision itself, not its rendered copy:
      # fmt-provision keeps only the presentation attributes (model, autonum,
      # obligation, ...). Copying identity attributes would duplicate the
      # provision's id and anchor on the child, which presentation id
      # validation flags (STANDOC_36).
      PROVISION_IDENTITY_ATTRIBUTES =
        %w(id anchor semx-id original-id).freeze

      def recommendation_base(node, klass)
        out = node.document.create_element(klass)
        node.attributes.each do |a|
          name, value = a.is_a?(Array) ? [a[0], a[1].value] : [a.name, a.value]
          next if PROVISION_IDENTITY_ATTRIBUTES.include?(name)

          out[name] = value
        end
        out
      end

      def recommendation_labels(node)
        [node.at(ns("./identifier")), node.at(ns("./title"))]
          .map do |n|
          to_xml(n&.children)
        end
      end

      def recommendation_attributes1(node, out)
        oblig = node["obligation"] and
          out << l10n("#{@labels['default']['obligation']}: #{oblig}")
        node.xpath(ns("./subject")).each do |subj|
          out << l10n("#{@labels['default']['subject']}: #{to_xml(semx_fmt_dup(subj))}")
        end
        node.xpath(ns("./inherit")).each do |i|
          out << recommendation_attr_parse(i, @labels["default"]["inherits"])
        end
        node.xpath(ns("./classification")).each do |c|
          out << recommendation_attr_keyvalue(c, "tag", "value")
        end
        out
      end

      def recommendation_attr_parse(node, label)
        l10n("#{label}: #{to_xml(semx_fmt_dup(node))}")
      end

      def recommendation_attr_keyvalue(node, key, value)
        tag = node.at(ns("./#{key}")) or return nil
        value = node.at(ns("./#{value}")) or return nil
        lbl = semx_fmt_dup(tag)
        lbl.children = Metanorma::Utils.strict_capitalize_first(lbl.text)
        l10n("#{to_xml(lbl)}: #{to_xml(semx_fmt_dup(value))}")
      end

      def recommendation_attributes(node, out)
        ret = recommendation_attributes1(node, [])
          .map { |a| "<em>#{a}</em>" }
        ret.empty? or
          out << "<p>#{ret.join("<br/>\n")}</p>"
        out
      end

      def reqt_component_type(node)
        klass = node.name
        klass == "component" and klass = node["class"]
        "requirement-#{klass}"
      end

      def requirement_component_parse(node, out)
        node["exclude"] == "true" and return out
        reqt_subpart?(node.name) and type = reqt_component_type(node)
        ret = semx_fmt_dup(node)
        descr_classif_render(node, ret)
        t = copy_style_attributes(node)
        type and t += " type='#{type}'"
        out << "<div#{t}>#{to_xml(ret)}</div>"
        out
      end

      def copy_style_attributes(node)
        t = ""
        %w(style keep-with-next keep-lines-together).each do |x|
          node[x] and t += " #{x}='#{node[x]}'"
        end
        t
      end

      def descr_classif_render(node, reqt)
        c = reqt.xpath(ns("./classification"))
        c.empty? and return
        ins = reqt.at(ns("./classification")).before("<dl/>").previous
        descr_classif_extract(node, ins)
        c.each(&:remove)
      end

      def descr_classif_extract(desc, ins)
        dlist = desc.xpath(ns("./classification"))
        dlist.each do |x|
          dt = semx_fmt_dup(x.at(ns("./tag")))
          dd = semx_fmt_dup(x.at(ns("./value")))
          ins << "<dt>#{to_xml dt}</dt><dd>#{to_xml dd}</dd>"
        end
      end
    end
  end
end
