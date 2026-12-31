module Metanorma
  module Presentation
  module HtmlSnippet
    module Lists
      # semantic list types which suppress list markers in rendering:
      # nobullet (metanorma), no-bullet / none (asciidoctor-derived)
      NO_BULLET_TYPES = %w(nobullet no-bullet none).freeze

      def list_title_parse(node, out)
        name = node.at(ns("./fmt-name")) or return
        out.p class: "ListTitle" do |p|
          name.children&.each { |n| parse(n, p) }
        end
      end

      # Bulletless lists carry a class, which the stylesheets use to
      # suppress the list markers (HTML) and which flags the Word
      # conversion to render the items as plain paragraphs.
      def list_base_class(node)
        NO_BULLET_TYPES.include?(node["type"]) and return "nobullet"
        node.name == "ol" && node["type"] == "boxed" and return "boxed"
        nil
      end

      def ul_attrs(node)
        { id: node["id"], class: merge_html_class(list_base_class(node), node),
          style: keep_style(node) }
      end

      def ul_parse(node, out)
        out.div(**attr_code(class: "ul_wrap")) do |div|
          n = node.at(ns("./fmt-ul")) and return fmt_ul_parse(node, n, out)
          list_title_parse(node, div)
          div.ul(**attr_code(ul_attrs(node))) do |ul|
            node.children.each { |n| n.name == "fmt-name" or parse(n, ul) }
          end
        end
      end

      def fmt_ul_parse(elem, fmt_ul, out)
        children_parse(fmt_ul, out)
        output_elem = out.parent.elements.last
        output_elem.parent["id"] = elem["id"]
        s = keep_style(elem) and output_elem.parent["style"] = s
      end

      OL_STYLE = {
        arabic: "1",
        boxed: "1",
        roman: "i",
        alphabet: "a",
        roman_upper: "I",
        alphabet_upper: "A",
      }.freeze

      def ol_style(type)
        type ||= :alphabet
        OL_STYLE[type.to_sym]
      end

      def ol_attrs(node)
        { # type: node["type"] ? ol_style(node["type"].to_sym) : ol_depth(node),
          type: ol_style(node["type"]&.to_sym),
          start: node["start"],
          id: node["id"],
          class: merge_html_class(list_base_class(node), node),
          style: keep_style(node)
        }
      end

      def ol_parse(node, out)
        out.div(**attr_code(class: "ol_wrap")) do |div|
          n = node.at(ns("./fmt-ol")) and return fmt_ul_parse(node, n, out)
          list_title_parse(node, div)
          div.ol(**attr_code(ol_attrs(node))) do |ol|
            node.children.each { |n| n.name == "fmt-name" or parse(n, ol) }
          end
        end
      end

      def li_checkbox(node)
        if node["uncheckedcheckbox"] == "true"
          '<span class="zzMoveToFollowing">' \
            '<input type="checkbox" checked="checked"/></span>'
        elsif node["checkedcheckbox"] == "true"
          '<span class="zzMoveToFollowing">' \
            '<input type="checkbox"/></span>'
        else ""
        end
      end

      def li_parse(node, out)
        out.li(**attr_code(id: node["id"])) do |li|
          li << li_checkbox(node)
          node.children.each do |n|
            n.name == "fmt-name" and next
            parse(n, li)
          end
        end
      end

      def dt_parse(dterm, term)
        if dterm.elements.empty?
          term.p do |p|
            dterm.children.each { |n| parse(n, p) }
          end
        else
          dterm.children.each { |n| parse(n, term) }
        end
      end

      def dt_dd?(node)
        %w{dt dd}.include? node.name
      end

      def dl_attrs(node)
        attr_code(id: node["id"], style: keep_style(node), class: node["class"])
      end

      def dl_parse(node, out)
        out.div(**attr_code(class: "figdl")) do |div|
          list_title_parse(node, div)
          div.dl(**dl_attrs(node)) do |v|
            node.elements.select { |n| dt_dd? n }.each_slice(2) do |dt, dd|
              dl_parse1(v, dt, dd)
            end
          end
          dl_parse_notes(node, div)
        end
      end

      def dl_parse_notes(node, out)
        node.elements.reject { |n| dt_dd?(n) || n.name == "fmt-name" }
          .each { |n| parse(n, out) }
      end

      def dl_parse1(dlist, dterm, ddef)
        dlist.dt(**attr_code(id: dterm["id"])) do |term|
          dt_parse(dterm, term)
        end
        dlist.dd(**attr_code(id: ddef["id"])) do |listitem|
          ddef.children.each { |n| parse(n, listitem) }
        end
      end
    end
  end
end
end
