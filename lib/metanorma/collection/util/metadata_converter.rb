# frozen_string_literal: true

module Metanorma
  class Collection
    module Util
      # The HTML block overrides the collection needs to render its
      # prefatory and final content snippets through #parse. Without them
      # a sourcecode block renders as a <p> that loses its whitespace, an
      # image loses its <picture> wrapper, and a term designation loses its
      # <dfn>. They came from the legacy IsoDoc::HtmlFunction::Html, which
      # B6 deleted (metanorma/metanorma#1545); only the block parsers are
      # kept, since this converter never builds a whole HTML document.
      module SnippetHtml
        def sourcecode_parse(node, out)
          n = node.at(ns("./fmt-sourcecode"))
          sourcecode_highlight_block(node, n, renderer: :html)
          # Resolve the wrapper after highlighting: the line-numbered
          # block's table is added by the highlighter, and a <table>
          # child means the wrapper is a figure, not a <pre>.
          sourcecode_wrap(node, n || node, out)
        end

        def sourcecode_wrap(node, body, out)
          tag, child_tag = sourcecode_tag(node)
          attr = sourcecode_attrs(node)
            .merge(class: merge_html_class("sourcecode", node))
          out.send tag, **attr do |div|
            sourcecode_pre_wrap(child_tag, body, div)
            annotation_parse(body, div)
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
              i["tag"] == "default" and next
              p.source **attr_code(altsource_attrs(i)
                .merge({ srcset: svg2datauri(i) }.compact))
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
            out.send designation_tag(node) do |d|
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

      # The converter surface the collection reads: docid prefixes
      # (#docid_prefix), i18n, document metadata (#info, #meta) and the
      # Liquid cover (#populate_template), plus #parse for the prefatory
      # and final content snippets. The metadata surface lives on
      # IsoDoc::Convert, which the presentation XML converter shares; the
      # snippets are HTML, so #parse takes the {SnippetHtml} overrides.
      #
      # The format stays :html, as the legacy converter's was, so a
      # +formats="html"+ passthrough in prefatory content is still kept.
      #
      # Loaded on first use: IsoDoc is in memory once the flavor is.
      class MetadataConverter < ::Metanorma::Presentation::XMLConvert
        include SnippetHtml

        def initialize(options)
          super
          @format = :html
          @suffix = "html"
        end
      end
    end
  end
end
