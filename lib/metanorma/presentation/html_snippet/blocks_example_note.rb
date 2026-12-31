module Metanorma
  module Presentation
  module HtmlSnippet
    module Blocks
      def example_label(_node, div, name)
        name.nil? and return
        div.p class: "example-title" do |_p|
          children_parse(name, div)
        end
      end

      EXAMPLE_TBL_ATTR =
        { class: "example_label", style: "width:82.8pt;padding:0 0 0 0;\
        margin-left:0pt;vertical-align:top;" }.freeze

      def example_div_attr(node)
        attr_code(id: node["id"], class: merge_html_class("example", node),
                  style: keep_style(node))
      end

      # used if we are boxing examples
      def example_div_parse(node, out)
        out.div(**example_div_attr(node)) do |div|
          example_label(node, div, node.at(ns("./fmt-name")))
          node.children.each do |n|
            parse(n, div) unless n.name == "fmt-name"
          end
        end
      end

      def example_table_attr(node)
        attr_code(id: node["id"], class: "example",
                  style: "border-collapse:collapse;border-spacing:0;" \
                         "#{keep_style(node)}")
      end

      EXAMPLE_TD_ATTR =
        { style: "vertical-align:top;padding:0;", class: "example" }.freeze

      def example_table_parse(node, out)
        out.table(**example_table_attr(node)) do |t|
          t.tr do |tr|
            tr.td(**EXAMPLE_TBL_ATTR) do |td|
              example_label(node, td, node.at(ns("./fmt-name")))
            end
            tr.td(**EXAMPLE_TD_ATTR) do |td|
              node.children.each do |n|
                parse(n, td) unless n.name == "fmt-name"
              end
            end
          end
        end
      end

      def example_parse(node, out)
        if node["collapsible"] == "true"
          example_collapsible_parse(node, out)
        else
          example_div_parse(node, out)
        end
      end

      # HTML5 collapsible example: label in <summary>, body in the example div
      def example_collapsible_parse(node, out)
        out.details(**example_collapsible_parse_attr) do |det|
          det.summary do |s|
            name = node.at(ns("./fmt-name")) and children_parse(name, s)
          end
          det.div(**example_div_attr(node)) do |div|
            node.children.each do |n|
              parse(n, div) unless n.name == "fmt-name"
            end
          end
        end
      end

      def example_collapsible_parse_attr
        @details_open ? { open: "open" } : {}
      end

      def block_body_first_elem(node)
        node.elements.each do |n|
          %w(title fmt-title fmt-xref-label fmt-name name)
            .include?(n.name) and next
          return n
        end
        nil
      end

      def starts_with_para?(node)
        elem = block_body_first_elem(node) or return false
        elem.name == "p" || block_body_first_elem(elem)&.name == "p" ||
          (elem.elements.first&.name == "semx" &&
            block_body_first_elem(elem.elements.first)&.name == "p")
      end

      def note_p_class
        nil
      end

      def note_p_parse(node, div)
        name = node.at(ns("./fmt-name"))
        para = node.at(ns("./p")) || node.at(ns("./semx/p"))
        div.p(**attr_code(class: note_p_class)) do |p|
          name and p.span class: "note_label" do |s|
            name.children.each { |n| parse(n, s) }
          end
          children_parse(para, p)
        end
        para.xpath("./following-sibling::*").each { |n| parse(n, div) }
      end

      def note_parse1(node, div)
        name = node.at(ns("./fmt-name")) and
          div.p(**attr_code(class: note_p_class)) do |p|
            p.span class: "note_label" do |s|
              name.remove.children.each { |n| parse(n, s) }
            end
          end
        children_parse(node, div)
      end

      def keep_style(node)
        ret = ""
        node["style"] and ret += "#{node['style']};"
        node["keep-with-next"] == "true" and
          ret += "page-break-after: avoid;"
        node["keep-lines-together"] == "true" and
          ret += "page-break-inside: avoid;"
        return nil if ret.empty?

        ret
      end

      def note_attrs(node)
        classes = node["type"]&.split(",") || []
        classes << "Note"
        node["class"] and classes << node["class"]
        attr_code(id: node["id"], class: classes.join(" "),
                  style: keep_style(node), coverpage: node["coverpage"])
      end

      def note_parse(node, out)
        @note = true
        out.div(**note_attrs(node)) { |div| note_body_parse(node, div) }
        @note = false
      end

      def note_body_parse(node, div)
        if node.at(ns("./fmt-name[@language]"))
          note_language_parse(node, div)
        elsif starts_with_para?(node)
          note_p_parse(node, div)
        else
          note_parse1(node, div)
        end
      end

      def note_language_parse(node, div)
        node.children.each do |child|
          child.name == "fmt-name" and next
          if child.name == "p"
            note_language_p_parse(child, div, note_paragraph_label(node, child))
          else
            parse(child, div)
          end
        end
      end

      def note_paragraph_label(node, para)
        primary, *translations = node.xpath(ns("./fmt-name"))
        translated = translations.find { |n| n["language"] == para["language"] }
        return translated if translated

        first_primary = node.xpath(ns("./p")).find do |p|
          p["language"].nil? || p["language"] == primary["language"].to_s
        end
        primary if para == first_primary
      end

      def note_language_p_parse(para, div, name)
        div.p(**attr_code(class: note_p_class, lang: para["language"])) do |p|
          name and p.span class: "note_label" do |s|
            children_parse(name, s)
          end
          children_parse(para, p)
        end
      end

      def admonition_name_parse(node, div, name)
        div.p class: "AdmonitionTitle #{admonition_subclass(node)}".strip,
              style: "text-align:center;" do |p|
          children_parse(name, p)
        end
      end

      def admonition_class(node)
        # metanorma/metanorma-standoc#1197: admonition @class is unused by the
        # type-driven labelling/numbering, so it is repurposed for additive
        # custom HTML classes appended after the built-in Admonition classes.
        ["Admonition", admonition_subclass(node), node["class"]]
          .compact.join(" ").strip
      end

      def admonition_subclass(node)
        case node["type"]
        when "important" then "AdmonitionImportant"
        when "warning" then "AdmonitionWarning"
        when "caution" then "AdmonitionCaution"
        when "todo" then "AdmonitionTodo"
        when "editor" then "AdmonitionEditor"
        when "editorial" then "AdmonitionEditorial"
        when "tip" then "AdmonitionTip"
        when "statement" then "AdmonitionStatement"
        when "box" then "AdmonitionBox"
        when "safety-precaution" then "AdmonitionSafetyPrecaution"
        else "AdmonitionOther"
        end
      end

      def admonition_name(node, _type)
        node&.at(ns("./fmt-name"))
      end

      def admonition_attrs(node)
        attr_code(id: node["id"], class: admonition_class(node),
                  style: keep_style(node), coverpage: node["coverpage"])
      end

      def admonition_parse(node, out)
        out.div(**admonition_attrs(node)) do |div|
          if starts_with_para?(node)
            admonition_p_parse(node, div)
          else
            admonition_parse1(node, div)
          end
        end
      end

      # code to allow name and first paragraph to be rendered in same block
      def admonition_p_parse(node, div)
        admonition_parse1(node, div)
      end

      # code to allow name and first paragraph to be rendered in same block
      def admonition_name_in_first_para(node, div)
        name = node.at(ns("./fmt-name"))
        para = node.at(ns("./p"))
        div.p do |p|
          if name = admonition_name(node, node["type"])&.remove
            name.children.each { |n| parse(n, p) }
            admonition_name_para_delim(p) # TODO to Presentation XML
          end
          para.children.each { |n| parse(n, p) }
        end
        para.xpath("./following-sibling::*").each { |n| parse(n, div) }
      end

      def admonition_name_para_delim(para)
        insert_tab(para, 1)
      end

      def admonition_parse1(node, div)
        name = admonition_name(node, node["type"])
        if name
          admonition_name_parse(node, div, name)
        end
        node.children.each { |n| parse(n, div) unless n.name == "fmt-name" }
      end
    end
  end
end
end
