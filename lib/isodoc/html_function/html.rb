require "fileutils"
require "base64"

module IsoDoc
  module HtmlFunction
    module Html
      def convert1(docxml, filename, dir)
        noko do |xml|
          xml.html lang: @lang.to_s do |html|
            info docxml, nil
            populate_css
            html.head { |head| define_head head, filename, dir }
            make_body(html, docxml)
          end
        end.join("\n")
      end

      def make_body1(body, _docxml)
        @bare and return
        body.div class: "title-section" do |div1|
          div1.p { |p| p << "&#xa0;" } # placeholder
        end
        section_break(body)
      end

      def make_body2(body, _docxml)
        @bare and return
        body.div class: "prefatory-section" do |div2|
          div2.p { |p| p << "&#xa0;" } # placeholder
        end
        section_break(body)
      end

      def googlefonts
        <<~HEAD.freeze
          <link href="https://fonts.googleapis.com/css?family=Overpass:300,300i,600,900" rel="stylesheet"/>
          <link href="https://fonts.googleapis.com/css?family=Lato:400,400i,700,900" rel="stylesheet"/>
        HEAD
      end

      def html_head
        <<~HEAD.freeze
          <title>#{@meta&.get&.dig(:doctitle)}</title>
          <script type="text/javascript" src="https://ajax.googleapis.com/ajax/libs/jquery/3.3.1/jquery.min.js"></script>

          <!--TOC script import-->
          <script type="text/javascript"  src="https://cdn.rawgit.com/jgallen23/toc/0.3.2/dist/toc.min.js"></script>
          <script type="text/javascript">#{toclevel}</script>

          <!--Google fonts-->
          <link rel="preconnect" href="https://fonts.gstatic.com"/>
          #{googlefonts}
          <!--Font awesome import for the link icon-->
          <link rel="stylesheet" href="https://use.fontawesome.com/releases/v5.0.8/css/solid.css" integrity="sha384-v2Tw72dyUXeU3y4aM2Y0tBJQkGfplr39mxZqlTBDUZAb9BGoC40+rdFCG0m10lXk" crossorigin="anonymous"/>
          <link rel="stylesheet" href="https://use.fontawesome.com/releases/v5.0.8/css/fontawesome.css" integrity="sha384-q3jl8XQu1OpdLgGFvNRnPdj5VIlCvgsDQTQB6owSOHWlAurxul7f+JpUOVdAiJ5P" crossorigin="anonymous"/>
          <style class="anchorjs"></style>
        HEAD
      end

      def html_button
        @bare and return ""
        '<button onclick="topFunction()" id="myBtn" ' \
        'title="Go to top">Top</button>'.freeze
      end

      def html_main(docxml)
        docxml.at("//head") << Nokogiri::HTML.fragment(html_head)
        d = docxml.at('//div[@class="main-section"]')
        d.name = "main"
        d.children.empty? or d.children.first.previous = html_button
      end

      def sourcecode_parse(node, out)
        n = node.at(ns("./fmt-sourcecode"))
        sourcecode_highlight_block(node, n, renderer: :html)
        # Resolve the wrapper after highlighting: the line-numbered
        # block's table is added by the highlighter, and a <table>
        # child means the wrapper is a figure, not a <pre>.
        tag, child_tag = sourcecode_tag(node)
        s = n || node
        attr = sourcecode_attrs(node)
          .merge(class: merge_html_class("sourcecode", node))
        out.send tag, **attr do |div|
          sourcecode_pre_wrap(child_tag, s, div)
          annotation_parse(s, div)
          sourcecode_name_parse(node, div, node.at(ns("./fmt-name")))
        end
      end

      def sourcecode_attrs(node)
        super.merge(spellcheck: "false", translation: "no")
      end

      def sourcecode_tag(node)
        ancestors = node.ancestors.map(&:name)
          .intersection(%w(sourcecode table))
        tag = ancestors.empty? ? "figure" : "pre"
        child_tag = "pre"
        tag == "pre" || node.at(ns(".//sourcecode | .//table")) and
          child_tag = "figure"
        [tag, child_tag]
      end

      def sourcecode_pre_wrap(tag, node, div)
        if tag == "pre"
          div.pre do |pre|
            sourcecode_parse1(node, pre)
          end
        else
          sourcecode_parse1(node, div)
        end
      end

      def sourcecode_name_parse(_node, div, name)
        name.nil? and return
        div.figcaption class: "SourceTitle" do |p|
          children_parse(name, p)
        end
      end

      def pseudocode_tag
        "figure"
      end

      def underline_parse(node, out)
        style = node["style"] ? " #{node['style']}" : ""
        attr = { style: "text-decoration: underline#{style}" }
        out.span(**attr) do |e|
          node.children.each { |n| parse(n, e) }
        end
      end

      def table_attrs(node)
        ret = super
        if node.at(ns("./colgroup"))
          ret[:style] ||= ""
          ret[:style] += "table-layout:fixed;"
        end
        ret
      end

      def svg_supply_viewbox(svg)
        svg_supply_viewbox?(svg) or return
        h = svg["height"].to_s[/\d+/].to_s
        w = svg["width"].to_s[/\d+/].to_s
        (h.to_i.positive? && w.to_i.positive?) or return
        svg["viewbox"] = "0 0 #{w} #{h}"
      end

      def svg_supply_viewbox?(svg)
        svg["viewbox"] and return false
        (svg["height"] && svg["width"]) or return false
        true
      end

      def image_body_parse_svg(svg, out)
        svg_supply_viewbox(svg)
        out.div class: "svg-container" do |div|
          div.parent.add_child(svg)
        end
      end

      def select_altsource?(_altsource, tags)
        tags.include?("html")
      end

      def image_body_parse(node, attrs, out)
        svg = node.at(".//m:svg", "m" => "http://www.w3.org/2000/svg")
        alts = select_altsource(node)
        if svg && alts.empty?
          image_body_parse_svg(svg, out)
        else
          image_body_parse_picture(node, attrs, alts, out)
        end
      end

      def image_body_parse_picture(node, _attrs, alts, out)
        out.picture do |p|
          alts.each do |i|
            if i["tag"] == "default" then next
            else
              p.source **attr_code(altsource_attrs(i)
                .merge({ srcset: svg2datauri(i) }.compact))
            end
          end
          image_picture_img(node, p)
        end
      end

      def image_picture_img(node, out)
        default = node.at(ns("./altsource[@tag = 'default']")) || node
        out.img **attr_code(image_attrs(default)
          .merge({ src: svg2datauri(default) }.compact))
      end

      def altsource_attrs(node)
        media = node["media"]
        media.blank? and media = "all"
        { srcset: node["src"], media: @c.decode(media), type: node["type"] }
      end

      def svg2datauri(node)
        svg = node.at(".//m:svg", "m" => "http://www.w3.org/2000/svg") or
          return nil
        v = Vectory::Svg.from_node(svg.parent)
        Vectory::Datauri.from_vector(v).content
      end

      def semx_parse(node, out)
        if %w(expression/name letter-symbol/name).include?(node["element"])
          tag = designation_tag(node)
          out.send tag do |d|
            children_parse(node, d)
          end
        else super
        end
      end

      def designation_tag(node)
        term = node.at("./ancestor::xmlns:term")
        if node["element"] == "expression/name"
          e = term.at(".//*[@id = '#{node['source']}']")
          # <expression type='abbreviation'><name>...
          e&.parent && e.parent["type"] == "abbreviation" and return "abbr"
        end
        "dfn"
      end

      def in_comment
        @in_comment
      end

      def comments(docxml, div); end
      def comment_cleanup(docxml); end
    end
  end
end
