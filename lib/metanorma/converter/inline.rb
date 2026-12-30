require "mime/types"
require "base64"
require "uri"
require "English"
require "plurimath"

module Metanorma
  module Standoc
    module Inline
      def inline_break(node)
        noko do |xml|
          xml << node.text
          xml.br
        end
      end

      def pass(node)
        "<passthrough-inline formats='metanorma'>#{node.content}</passthrough-inline>"
      end

      def page_break(node)
        attrs = {}
        node.option?("landscape") and attrs[:orientation] = "landscape"
        node.option?("portrait") and attrs[:orientation] = "portrait"
        noko { |xml| xml.pagebreak **attr_code(attrs) }
      end

      def thematic_break(_node)
        # noko(&:hr).join # Do not do this, noko blows up
        noko { |xml| xml.hr } # rubocop:disable Style/SymbolProc
      end

      def latex_parse1(text, block)
        lxm_input = @c.decode(text)
        results = Plurimath::Math.parse(lxm_input, "latex")
          .to_mathml(display_style: block)
        if results.nil?
          @log.add("STANDOC_51", nil, params: [lxm_input])
          return
        end
        results.sub(%r{<math ([^>]+ )?display="block"}, "<math \\1")
      end

      def stem_parse(text, xml, style, node)
        attrs, text = stem_attrs(node, text)
        if /&lt;([^:>&]+:)?math(\s+[^>&]+)?&gt; |
          <([^:>&]+:)?math(\s+[^>&]+)?>/x.match? text
          xml.stem **attrs, type: "MathML" do |s|
            s << xml_encode(text)
          end
        elsif style == :latexmath then latex_parse(text, xml, attrs)
        else
          xml.stem text&.gsub("&amp;#", "&#") || "",
                   **attrs, type: "AsciiMath"
        end
      end

      STEM_ATTRS = "number-format".freeze

      def stem_attrs(node, text)
        attrs = STEM_ATTRS.split("|").each_with_object({}) do |k, m|
          n = node.attr(k) and m[k.to_sym] = n
        end
        while m = /^(#{STEM_ATTRS})(=[^%]+)?%(.*)$/o.match(text)
          text = m[3]
          attrs[m[1].to_sym] = m[2]&.sub(/^=/, "")
        end
        [{ block: node.block? }.merge(attrs), text]
      end

      def latex_parse(text, xml, attr)
        latex = latex_parse1(text, attr[:block]) or
          return xml.stem **attr, type: "MathML"
        xml.stem **attr, type: "MathML" do |s|
          math = Moxml.new.parse_fragment(latex.sub(/<\?[^>]+>/, "")).first
          math.delete("alttext")
          s.parent.children = math.to_xml
          s << "<latexmath>#{text}</latexmath>"
        end
      end

      def highlight_parse(text, xml)
        add_noko_elem(xml, "span", text, class: "fmt-hi")
      end

      def inline_quoted(node)
        noko do |xml|
          case node.type
          when :emphasis then xml.em { |s| s << node.text }
          when :strong then xml.strong { |s| s << node.text }
          when :monospaced then xml.tt { |s| s << node.text }
          when :double then xml << "“#{node.text}”"
          when :single then xml << "‘#{node.text}’"
          when :superscript then xml.sup { |s| s << node.text }
          when :subscript then xml.sub { |s| s << node.text }
          when :asciimath then stem_parse(node.text, xml, :asciimath, node)
          when :latexmath then stem_parse(node.text, xml, :latexmath, node)
          when :mark then highlight_parse(node.text, xml)
          else
            case node.role
              # the following three are legacy, they are now handled by macros
            when "alt"
              term_designation(xml, node, "admitted", node.text)
            when "deprecated"
              term_designation(xml, node, "deprecates", node.text)
            when "domain", "strike", "underline", "smallcap", "keyword"
              xml.send(node.role) { |s| s << node.text }
            when /^css /
              xml.span style: node.role.sub(/^css /, "") do |s|
                s << node.text
              end
            when /:/
              xml.span **attr_code(hash2styles(node.role)) do |s|
                s << node.text
              end
            else
              xml << node.text
            end
          end
        end
      end

      def hash2styles(role)
        CSV.parse_line(role, liberal_parsing: true)
          .each_with_object({}) do |r, m|
          kv = r.split(":", 2).map(&:strip)
          case kv[0]
          when "custom-charset"
            m[kv[0]] = kv[1]
          end
        end
      end

      def image_mimetype(uri)
        types = if /^data:/.match?(uri) then Vectory::Utils::datauri2mime(uri)
                else MIME::Types.type_for(uri)
                end
        types.first.to_s
      end

      def image_attributes(node, src: true, altmedia: nil)
        if src
          sourceuri = image_src_uri(node)
          uri = sourceuri
          type = image_mimetype(uri)
          uri = uri.sub(%r{^data:image/\*;}, "data:#{type};")
        end
        image_attributes1(node, uri, sourceuri, type, altmedia)
      end

      def image_src_uri(node)
        nodetarget = node.attr("target") || node.target
        if Gem.win_platform? && /^[a-zA-Z]:/.match?(nodetarget)
          nodetarget.prepend("/")
        end
        uri = node.image_uri(nodetarget)
        return svg_data_uri(uri) if %r{\Adata:image/svg\+xml[;,]}i.match?(uri)

        if Gem.win_platform? && /^\/[a-zA-Z]:/.match?(uri)
          uri = uri[1..]
        end
        uri
      end

      # Vectory expects base64 when detecting and reading data images.
      def svg_data_uri(uri)
        return uri if uri.start_with?("data:image/svg+xml;base64,")

        meta, data = uri.split(",", 2)
        data or return uri
        bytes = URI::DEFAULT_PARSER.unescape(data)
        bytes = Base64.decode64(bytes) if /;base64\z/i.match?(meta)
        "data:image/svg+xml;base64,#{Base64.strict_encode64(bytes)}"
      end

      # empty-string dimensions (image::x.png["","",""]) must fall back to
      # "auto": ImageSize admits only numbers, percentages, or "auto"
      def image_dim_attr(node, key)
        ret = node.attr(key)
        ret.nil? || ret.empty? ? "auto" : ret
      end

      def image_attributes1(node, uri, sourceuri, type, altmedia)
        /^data:/.match?(sourceuri) and sourceuri = nil
        attr_code(altmedia_id_attr(node, altmedia)
          .merge(src: uri, mimetype: type,
                 height: image_dim_attr(node, "height"),
                 width: image_dim_attr(node, "width"),
                 filename: node.attr("filename") || sourceuri,
                 title: node.attr("titleattr"),
                 media: node.attr("media"), altmedia: altmedia,
                 fonts: node.attr("fonts"),
                 alt: node.alt == node.attr("default-alt") ? nil : node.alt))
      end

      def altmedia_id_attr(node, altmedia)
        ret = id_attr(node)
        if altmedia
          add_id(ret)
          ret.delete(:anchor)
        end
        ret
      end

      def inline_image(node)
        noko do |xml|
          xml.image **image_attributes(node)
        end
      end

      def inline_indexterm(node)
        noko do |xml|
          node.type == :visible and xml << node.text
          terms, see, also = inline_indexterm_extract(node)
          (see || also) or inline_indexterm1(xml, terms)
          also and
            inline_indexterm_see(xml, terms, also, true)
          see and
            inline_indexterm_see(xml, terms, [see], false)
        end
      end

      def inline_indexterm_extract(node)
        terms = node.attr("terms") || [node.text]
        see = node.attr("see")
        also = node.attr("see-also")
        [terms, see, also]
      end

      def inline_indexterm1(xml, terms)
        xml.index do |i|
          add_noko_elem(i, "primary", terms[0])
          add_noko_elem(i, "secondary", terms[1])
          add_noko_elem(i, "tertiary", terms[2])
        end
      end

      def inline_indexterm_see(xml, terms, ref, also)
        ref.each do |r|
          xml.index_xref also: also do |i|
            add_noko_elem(i, "primary", terms[0])
            add_noko_elem(i, "secondary", terms[1])
            add_noko_elem(i, "tertiary", terms[2])
            add_noko_elem(i, "target", r)
          end
        end
      end
    end
  end
end
