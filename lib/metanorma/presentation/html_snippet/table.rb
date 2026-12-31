module Metanorma
  module Presentation
  module HtmlSnippet
    module Table
      def table_title_parse(node, out)
        name = node.at(ns("./fmt-name"))
        summ =  node["summary"]
        name || summ or return
        # out.p class: "TableTitle", style: "text-align:center;" do |p|
        out.caption do |p|
          children_parse(name, p)
          name and secondary_caption_lines(name, p, "TableTitle")
          summ and p.span style: "display:none" do |s|
            s << summ
          end
        end
      end

      def thead_parse(node, table)
        thead = node.at(ns("./thead"))
        if thead
          table.thead do |h|
            thead.element_children.each_with_index do |n, i|
              tr_parse(n, h, i, thead.xpath(ns("./tr")).size, true)
            end
          end
        end
      end

      def tbody_parse(node, table)
        tbody = node.at(ns("./tbody")) or return
        rowcount = tbody.xpath(ns("./tr")).size
        table.tbody do |h|
          tbody.element_children.each_with_index do |n, i|
            tr_parse(n, h, i, rowcount, false)
          end
        end
      end

      def tfoot_parse(node, table)
        tfoot = node.at(ns("./tfoot"))
        if tfoot
          table.tfoot do |h|
            tfoot.element_children.each_with_index do |n, i|
              tr_parse(n, h, i, tfoot.xpath(ns("./tr")).size, false)
            end
          end
        end
      end

      # Bordering is governed by %plain only, NOT by the presence of a custom
      # @class (metanorma/metanorma-pdfa#33). A non-plain table -- including one
      # carrying a custom class, or the internal modspec variant -- keeps the
      # ISO borders. The internal `sourcecode-line-table` (sourcecode line numbering)
      # and `dl` (a definition list rendered as a table) are exceptions: like
      # %plain they are unbordered and mutually exclusive with MsoISOTable.
      def bordered_table_style(node, klass = nil)
        node["plain"] == "true" and return ""
        %w(sourcecode-line-table dl).include?(klass) and return ""
        "border-width:1px;border-spacing:0;"
      end

      def table_attrs(node)
        c = node["class"]
        style = table_attrs_style(node, c)
        attr_code(id: node["id"],
                  class: table_html_class(node, c),
                  style: style, title: node["alt"])
      end

      # metanorma/metanorma-pdfa#33: a custom @class is ADDITIVE -- it augments
      # the computed base class (MsoISOTable, or "plain" under %plain) rather
      # than replacing it, and is orthogonal to bordering. `modspec`, the
      # sourcecode line-numbering `sourcecode-line-table`, and `dl` (a definition list
      # rendered as a table) stay grandfathered internal values with replace
      # semantics (mutually exclusive with MsoISOTable).
      def table_html_class(node, custom)
        node["plain"] == "true" and return ["plain", custom].compact.join(" ")
        %w(modspec sourcecode-line-table dl).include?(custom) and return custom
        ["MsoISOTable", custom].compact.join(" ")
      end

      def table_attrs_style(node, klass)
        width = node["width"] ? "width:#{node['width']};" : nil
        bordered = bordered_table_style(node, klass)
        style = node["style"] ? "" : "#{bordered}#{width}"
        style += keep_style(node) || ""
        style.empty? and style = nil
        style
      end

      def colgroup(node, table)
        colgroup = node.at(ns("./colgroup")) or return
        table.colgroup do |cg|
          colgroup.xpath(ns("./col")).each do |c|
            cg.col style: "width: #{c['width']};"
          end
        end
      end

      def table_parse(node, out)
        @in_table = true
        out.table(**table_attrs(node)) do |t|
          table_title_parse(node, t)
          table_parse_core(node, t)
          table_parse_tail(node, t)
        end
        @in_table = false
      end

      def table_parse_tail_elems
        ["./key", "./fmt-source", "./note",
         "./fmt-footnote-container/fmt-fn-body"]
      end

      def table_parse_tail(node, out)
        table_parse_tail?(node) or return
        tfoot = table_get_or_make_tfoot(out.parent)
        ins = new_fullcolspan_row(out.parent, tfoot)
        b = Moxml::Builder.with(ins)
        table_parse_tail_elems.each do |k|
          node.xpath(ns(k)).each { |n| parse(n, b) }
        end
      end

      def table_parse_tail?(node)
        table_parse_tail_elems.each do |k|
          !node.xpath(ns(k)).empty? and return true
        end
        false
      end

      def table_parse_core(node, out)
        colgroup(node, out)
        thead_parse(node, out)
        tbody_parse(node, out)
        tfoot_parse(node, out)
      end

      SW = "solid windowtext".freeze

      # def make_tr_attr(td, row, totalrows, cols, totalcols, header)
      # border-left:#{col.zero? ? "#{SW} 1.5pt;" : "none;"}
      # border-right:#{SW} #{col == totalcols && !header ? "1.5" : "1.0"}pt;

      def make_tr_attr(cell, row, totalrows, header, bordered)
        style = cell.name == "th" ? "font-weight:bold;" : ""
        cell["style"] and style += "#{cell['style']};"
        cell["align"] and style += "text-align:#{cell['align']};"
        cell["valign"] and style += "vertical-align:#{cell['valign']};"
        rowmax = cell["rowspan"] ? row + cell["rowspan"].to_i - 1 : row
        style += make_tr_attr_style(row, rowmax, totalrows, header, bordered)
        header and scope = (cell["colspan"] ? "colgroup" : "col")
        !header && cell.name == "th" and
          scope = (cell["rowspan"] ? "rowgroup" : "row")
        { rowspan: cell["rowspan"], colspan: cell["colspan"],
          style: style.delete("\n"), scope: scope, class: cell["class"] }
      end

      def make_tr_attr_style(row, rowmax, totalrows, _header, bordered)
        bordered or return ""
        <<~STYLE.delete("\n")
          border-top:#{row.zero? ? "#{SW} 1.5pt;" : 'none;'}
          border-bottom:#{SW} #{rowmax >= totalrows ? '1.5' : '1.0'}pt;
        STYLE
      end

      # Cell bordering follows %plain only, not the custom @class, with
      # `sourcecode-line-table` excluded like %plain (see bordered_table_style).
      # metanorma/metanorma-pdfa#33
      def table_bordered?(node)
        table = node.parent.parent
        table["plain"] == "true" and return false
        %w(sourcecode-line-table dl).include?(table["class"]) and return false
        true
      end

      # Defaults cover the bare-tr dispatch in ToWordHtml#parse, which had
      # called this with two arguments (unsatisfiable) since 2018: a tr
      # outside tbody/thead context renders as an unbordered plain row
      # instead of crashing (metanorma-pdfa#84)
      def tr_parse(node, out, ord = 0, totalrows = 1, header = false)
        out.tr(**attr_code(style: node["style"])) do |r|
          node.elements.each do |td|
            attrs = make_tr_attr(td, ord, totalrows - 1, header,
                                 table_bordered?(node))
            r.send td.name, **attr_code(attrs) do |entry|
              td.children.each { |n| parse(n, entry) }
            end
          end
        end
      end

      def remove_bottom_border(cell)
        # [^;]* (not +): the preceding property name is the unambiguous
        # delimiter, so zero-or-more is equivalent and avoids polynomial
        # backtracking on the value portion.
        cell["style"] &&=
          cell["style"].gsub(/border-bottom:[^;]*;/, "border-bottom:0pt;")
      end

      def table_get_or_make_tfoot(table)
        tfoot = table.at(".//tfoot")
        if tfoot.nil?
          table.add_child("<tfoot></tfoot>")
          tfoot = table.at(".//tfoot")
        else
          tfoot.xpath(".//td | .//th").each { |td| remove_bottom_border(td) }
        end
        tfoot
      end

      def new_fullcolspan_row(table, tfoot)
        # how many columns in the table?
        cols = 0
        table.at(".//tr").xpath("./td | ./th").each do |td|
          cols += (td["colspan"] ? td["colspan"].to_i : 1)
        end
        table["class"].nil? or # = plain table
          s = "style='border-top:0pt;border-bottom:#{SW} 1.5pt;'"
        tfoot.add_child("<tr><td colspan='#{cols}' #{s}/></tr>")
        tfoot.xpath(".//td").last
      end
    end
  end
end
end
