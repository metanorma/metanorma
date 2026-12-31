require_relative "inline_simple"

module Metanorma
  module Presentation
  module HtmlSnippet
    module Inline
      def link_parse(node, out)
        url = link_parse_url(node)
        out.a(**attr_code(href: url, title: node["alt"],
                          class: node["style"])) do |l|
          if node.elements.empty? && node.text.strip.empty?
            l << @c.encode(node["target"].sub(/^mailto:/, ""), :basic,
                           :hexadecimal)
          else children_parse(node, l)
          end
        end
      end

      def link_parse_url(node)
        url = node["target"]
        node["update-type"] == "true" and url = suffix_url(url)
        url
      end

      # Presentation XML classes which we need not pass on to HTML or DOC
      SPAN_UNWRAP_CLASSES =
        %w[fmt-caption-label fmt-label-delim fmt-caption-delim fmt-autonum-delim
           fmt-element-name fmt-conn fmt-comma fmt-enum-comma fmt-obligation
           fmt-xref-container fmt-designation-field].freeze

      def span_parse(node, out)
        klass = node["style"] || node["class"]
        if klass && !SPAN_UNWRAP_CLASSES.include?(klass)
          out.span(**attr_code(style: node["style"],
                               class: node["class"])) do |s|
            children_parse(node, s)
          end
        else children_parse(node, out)
        end
      end

      # todo PRESENTATION XML
      def callout_parse(node, out)
        out << " &lt;#{node.text}&gt;"
      end

      def no_locality_parse(node, out)
        node.children.each do |n|
          parse(n, out) unless %w{locality localityStack}.include? n.name
        end
      end

      def xref_parse(node, out)
        if %w(short full).include?(node["style"])
          no_locality_parse(node, out)
        else
          target = if node["target"].include?("#")
                     node["target"].sub("#", ".html#")
                   else
                     "##{node['target']}"
                   end
          out.a(href: target) { |l| no_locality_parse(node, l) }
        end
      end

      def suffix_url(url)
        url.nil? || %r{^https?://|^#}.match?(url) and return url
        File.extname(url).empty? or return url
        url.sub(/#{File.extname(url)}$/, ".html")
      end

      def eref_parse(node, out)
        no_locality_parse(node, out)
      end

      def origin_parse(node, out)
        if t = node.at(ns("./termref"))
          termrefelem_parse(t, out)
        else
          no_locality_parse(node, out)
        end
      end

      # todo PRESENTATION XML
      def termrefelem_parse(node, out)
        if node.text.strip.empty?
          out << "Termbase #{node['base']}, term ID #{node['target']}"
        else children_parse(node, out)
        end
      end

      def stem_parse(node, out)
        ret = stem_content_node(node)
        ooml, text_only = stem_parse1(ret, node["type"])
        klass = text_only ? {} : { class: "stem" }
        out.span(**klass) do |span|
          span.parent.add_child ooml
        end
      end

      # The presentation layer wraps the stem's content in a
      # semx[@element = 'stem'] child; the stem itself otherwise. This is
      # the first element child in practice, so a direct scan replaces the
      # per-stem namespaced XPath (one evaluation per stem, and a
      # math-heavy table document carries one stem per cell).
      def stem_content_node(node)
        c = node.element_children.find do |e|
          e.name == "semx" && e["element"] == "stem"
        end
        c || node
      end

      def stem_parse1(ret, type)
        case type
        when "AsciiMath" then asciimath_parse(ret)
        when "MathML" then mathml_parse(ret)
        when "LaTeX" then latexmath_parse(ret)
        else [html_entities.encode(ret.text),
              /^[[0-9,.+-]]*$/.match?(ret.text)]
        end
      end

      MATHML = { "m" => "http://www.w3.org/1998/Math/MathML" }.freeze

      def mathml_parse(node)
        # Direct child scan: the two namespaced XPaths this replaces ran
        # once per stem and matched nothing on the common MathML-only stem.
        node.element_children.each do |e|
          case e.name
          when "asciimath", "latexmath" then e.remove
          when "br" then e.namespace = nil
          end
        end
        [node.children, node.elements.empty?]
      end

      def asciimath_parse(node)
        a = node.at(ns("./asciimath"))&.text || node.text
        ["#{@openmathdelim}#{html_entities.encode(a)}" \
         "#{@closemathdelim}", /^[[0-9,.+-]]*$/.match?(a)]
      end

      def latexmath_parse(node)
        a = node.at(ns("./latexmath"))&.text || node.text
        [html_entities.encode(a), /^[[0-9,.+-]]*$/.match?(a)]
      end

      def image_attrs(node)
        { src: node["src"],
          height: node["height"] || "auto",
          width: node["width"] || "auto",
          title: node["title"],
          alt: node["alt"] }
      end

      def image_parse(node, out)
        image_body_parse(node, image_attrs(node), out)
      end

      def image_body_parse(node, attrs, out)
        n = select_altsource(node)
        if n.empty?
          out.img(**attr_code(attrs))
        else
          image_parse(n.first, out)
        end
      end

      def select_altsource(node)
        ret = node.xpath(ns("./altsource")).each_with_object([]) do |a, m|
          tags = a["tag"].split(/,\s*/)
          select_altsource?(a, tags) and m << a
        end
        ret.empty? and
          ret = node.xpath(ns("./altsource")).each_with_object([]) do |a, m|
            a["tag"] == "default" and m << a
          end
        ret
      end

      def select_altsource?(_altsource, tags)
        tags.include?("doc")
      end

      def smallcap_parse(node, xml)
        xml.span style: "font-variant:small-caps;" do |s|
          children_parse(node, s)
        end
      end

      def text_parse(node, out)
        node.nil? || node.text.nil? and return
        text = node.to_s
        @sourcecode == "pre" and
          text = text.gsub("\n", "<br/>").gsub("<br/> ", "<br/>&#xa0;")
        @sourcecode and
          text = text.gsub(/ (?= )/, "&#xa0;")
        out << text
      end

      def add_parse(node, out)
        out.span class: "addition" do |e|
          children_parse(node, e)
        end
      end

      def del_parse(node, out)
        out.span class: "deletion" do |e|
          children_parse(node, e)
        end
      end

      def error_parse(node, out)
        text = node.to_xml.gsub("<", "&lt;").gsub(">", "&gt;")
        out.para do |p|
          p.b(role: "strong") { |e| e << text }
        end
      end

      def ruby_parse(node, out)
        out.ruby do |e|
          children_parse(node, e)
        end
      end

      def rt_parse(node, out)
        out.rt do |e|
          children_parse(node, e)
        end
      end

      def rb_parse(node, out)
        out.rb do |e|
          children_parse(node, e)
        end
      end

      def semx_parse(node, out)
        if @unresolved_eref_markers && node["element"] == "eref" &&
           !(eref = semx_eref(node)).nil? &&
           !(bibitemid = eref["bibitemid"]).to_s.empty?
          unresolved_eref_span(node, out, eref, bibitemid)
        else
          children_parse(node, out)
        end
      end

      # The <eref> element this <semx element="eref" source="…"> companion
      # was generated for, looked up by the eref's id.
      def semx_eref(node)
        source_id = node["source"] or return nil
        node.document.at_xpath("//*[local-name()='eref'][@id='#{source_id}']")
      end

      def unresolved_eref_span(node, out, eref, bibitemid)
        attrs = { class: "unresolved-eref", "data-bibitemid" => bibitemid }
        citeas = eref["citeas"]
        attrs["data-citeas"] = citeas if citeas && !citeas.empty?
        out.span(**attrs) { |s| children_parse(node, s) }
      end

      def children_parse(node, out)
        node&.children&.each { |n| parse(n, out) }
      end

      def fmt_name_parse(node, out)
        children_parse(node, out)
      end

      def fmt_identifier_parse(node, out)
        out.span style: "white-space: nowrap;" do |s|
          children_parse(node, s)
        end
      end
    end
  end
end
end
