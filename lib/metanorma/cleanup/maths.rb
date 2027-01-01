require_relative "mathvariant"
require "plurimath/mathml/uncertainty_marker"

module Metanorma
  module Standoc
    module Maths
      def asciimath_cleanup(xml)
        !@keepasciimath and asciimath2mathml(xml)
      end

      def asciimath2mathml(xml)
        xpath = xml.xpath("//stem[@type = 'AsciiMath']")
        xpath.each_with_index do |x, i|
          progress_conv(i, 500, xpath.size, 1000, "AsciiMath")
          asciimath2mathml_indiv(x)
        end
        asciimath2mathml_wrap(xml)
      end

      def asciimath2mathml_indiv(elem)
        elem["type"] = "MathML"
        expr = @c.decode(elem.text)
        expr.strip.empty? and return
        ret = asciimath_parse(expr, elem)&.strip
        ret += "<asciimath>#{@c.encode(expr, :basic)}</asciimath>"
        elem.children = ret
      rescue StandardError => e
        asciimath2mathml_err(elem.to_xml, e)
      end

      MATHML_NS = "http://www.w3.org/1998/Math/MathML".freeze
      # unitsml/plurimath emit a stray xml="..." namespace attribute on xml:id carriers;
      # the xml prefix is always bound, so the attribute is dropped before
      # the fragment is parsed into the document.
      XML_NS_DECL = %r{ xml="http://www\.w3\.org/XML/1998/namespace"}

      def asciimath_parse(expr, elem)
        if NUMERIC_REGEX.match?(expr)
          @novalid or elem["validate"] = "false"
          <<~MATH
            <math xmlns='#{MATHML_NS}' displaystyle='false'><mn>#{expr}</mn></math>
          MATH
        else
          expr.strip.empty? and return
          unitsml = expr.include?("unitsml") ?
                      { unitsml: { xml: true, multiplier: :space } } : {}
          asciimath_to_mathml(expr, elem["block"], unitsml)
        end
      end

      # Plurimath's AsciiMath parse is the expensive step of
      # asciimath_cleanup (tens of milliseconds per formula), and
      # standards reuse the same symbols many times over: the smoke
      # sample carries 32 stems but 19 distinct expressions. Identical
      # formulas in one conversion are parsed once. The value is frozen:
      # callers compose new strings from it.
      def asciimath_to_mathml(expr, block, unitsml)
        (@asciimath_mathml ||= {})[[expr, block, unitsml]] ||=
          Plurimath::Math.parse(expr, "asciimath")
            .to_mathml(**{ display_style: block }.merge(unitsml))
            .gsub(XML_NS_DECL, "").freeze
      end

      def asciimath2mathml_err(text, expr)
        @log.add("STANDOC_6", nil, params: [expr, text])
      end

      def asciimath2mathml_wrap(xml)
        xml.xpath("//*[local-name() = 'math'][@display]").each do |y|
          y.delete("display")
        end
        # x.xpath("//stem").each do |y|
        # y.next_element&.name == "asciimath" and y << y.next_element
        # end
        xml
      end

      def mathml_xml_cleanup(stem)
        xml_unescape_mathml(stem)
        mathml_namespace(stem)
        mathml_preserve_space(stem)
      end

      def progress_conv(idx, step, total, threshold, msg)
        (idx % step).zero? && total > threshold && idx.positive? or return
        warn "#{msg} #{idx} of #{total}"
      end

      def xml_unescape_mathml(xml)
        if xml.children.any?(&:element?)
          # The stem macro hands the builder raw markup, so a MathML
          # fragment whose flavor prefix is unbound at the root parses
          # into bare "mml:"-named elements; namespace-aware cleanup
          # cannot see them. Re-normalize over the serialized tree.
          # The prefix strip matches element names only: attribute values
          # may carry colons (MathML 4 intent markers, standoc#1495).
          xml.children = xml.children.to_xml
            .gsub(/<[A-Za-z_][-\w.]*:/, "<").gsub(/<\/[A-Za-z_][-\w.]*:/, "</")
            .gsub(/\s+xmlns:[^=]+="[^"]*"/, "")
        else
          xml.children = xml.text.gsub("&lt;", "<").gsub("&gt;", ">")
            .gsub("&quot;", '"').gsub("&apos;", "'").gsub("&amp;", "&")
            .gsub(/<[A-Za-z_][-\w.]*:/, "<").gsub(/<\/[A-Za-z_][-\w.]*:/, "</")
        end
      end

      def mathml_preserve_space(math)
        math.xpath(".//m:mtext", "m" => MATHML_NS).each do |x|
          x.children = x.children.to_xml
            .gsub(/^\s/, "&#xA0;").gsub(/\s$/, "&#xA0;")
        end
      end

      def mathml_namespace(stem)
        stem.xpath("./*[local-name() = 'math']").each do |x|
          if (prefix = x.name[/\A([^:]+):/, 1])
            # a stem may arrive with a prefixed MathML root (mml:math);
            # a default namespace does not bind that prefix, so the
            # serialized document is not well-formed. Bind the prefix.
            x.add_namespace_definition(prefix, MATHML_NS)
          else
            x.default_namespace = MATHML_NS
          end
        end
      end

      UNITSML_NS = "https://schema.unitsml.org/unitsml/1.0".freeze

      def add_misc_container(xmldoc)
        ins = xmldoc.at("//metanorma-extension")
        return ins if ins

        a = xmldoc.xpath("//termdocsource")&.last || xmldoc.at("//bibdata") ||
          xmldoc.root.children.first
        # Create in the document's pool and return the node: a
        # fragment-parsed node belongs to another Moxml document, and
        # re-querying it back can miss on the native Leptris lane.
        ins = xmldoc.create_element("metanorma-extension")
        a.next = ins
        ins
      end

      def mathml_unitsml(xmldoc)
        xmldoc.at(".//m:*", "m" => UNITSML_NS) or return
        misc = add_misc_container(xmldoc)
        unitsml = misc.add_child("<UnitsML xmlns='#{UNITSML_NS}'/>").first
        %w(Unit CountedItem Quantity Dimension Prefix).each do |t|
          gather_unitsml(unitsml, xmldoc, t)
        end
      end

      def gather_unitsml(unitsml, xmldoc, tag)
        tags = xmldoc.xpath(".//m:#{tag}", "m" => UNITSML_NS)
          .each_with_object({}) do |x, m|
          m[x["id"]] = x.remove
        end
        tags.empty? and return
        set = unitsml.add_child("<#{tag}Set/>").first
        tags.each_value { |v| set << v }
      end

      def asciimath2unitsml_options
        { multiplier: :space }
      end

      def mathml_mn_format(math)
        math["number-format"] or return
        math.xpath(".//m:mn", "m" => MATHML_NS).each do |m|
          uncertainty_payload?(m) and next
          profile = mathml_mn_profile(m)
          attr = profile.each_with_object([]) do |(k, v), acc|
            v == "nil" and next
            acc << "#{k}='#{@c.decode v}'"
          end.join(",")
          attr.empty? or m["data-metanorma-numberformat"] = attr
        end
      end

      def mathml_mn_profile(mnum)
        fmt = @numberfmt_default&.dup || {}
        fmt1 = {}
        fmt2 = kv_parse(mnum["data-metanorma-numberformat"] || "")
        if fmt2["profile"]
          fmt1 = @numberfmt_prof[fmt2["profile"]] || {}
          fmt2.delete("profile")
        end
        fmt.merge(fmt1).merge(fmt2)
      end

      def mathml_stem_format(stem)
        f = mathml_stem_format_attr(stem) or return
        attr = quoted_csv_split(f, ",").map do |x|
          m = /^(.+?)=(.+)?$/.match(x) or next
          "#{m[1]}='#{@c.decode m[2]}'"
        end.join(",")
        stem.xpath(".//m:mn", "m" => MATHML_NS).each do |m|
          uncertainty_payload?(m) and next
          attr.empty? or m["data-metanorma-numberformat"] = attr
        end
      end

      # An <mn> under the mrow that carries a measurement-uncertainty marker
      # (plurimath#493): its digits are the statement — the GUM concise form's
      # decimal-place alignment, validated on parse — so no number format is
      # stamped on it; the presentation pass localises separators only
      # (isodoc#1008).
      def uncertainty_payload?(num)
        mrow = num.at_xpath("ancestor::m:mrow[@intent][1]", "m" => MATHML_NS)
        mrow && Plurimath::Mathml::UncertaintyMarker.marker?(mrow["intent"])
      end

      def mathml_stem_format_attr(stem)
        f = stem["number-format"] || @numberfmt_formula or return
        if f == "nil"
          stem.delete("number-format")
          return
        end
        f == "default" or return f
        if @numberfmt_default.empty? then "notation='basic'"
        else @numberfmt_default&.map { |k, v| "#{k}='#{v}'" }&.join(",")
        end
      end

      def mathml_number_format(stem)
        mathml_stem_format(stem)
        mathml_mn_format(stem)
        stem.delete("number-format")
      end

      def mathml_cleanup(xmldoc)
        mathml_number_to_mathml(xmldoc)
        stems = xmldoc.xpath("//stem[@type = 'MathML'][not(@validate = 'false')]")
        # Cleanup rewrites each stem's children while mathvariant reads
        # the stems back through XPath; the two passes are independent per
        # stem. Run every mutation before the queries: the XPath document
        # order index is memoized per tree state, so interleaving pays a
        # fresh whole-document index for every stem (2000-stem standards
        # spent half their compile in it).
        stems.each { |x| mathml_xml_cleanup(x) }
        stems.each { |x| mathml_mathvariant(x) } # rubocop:disable Style/CombinableLoops
        xmldoc.xpath("//stem[@type = 'MathML']")
          .each { |x| mathml_number_format(x) }
        mathml_unitsml(xmldoc)
      end

      def mathml_number_to_mathml(xmldoc)
        xmldoc.xpath("//mathml-number").each do |n|
          n.name = "stem"
          n["type"] = "MathML"
          n["block"] = "false"
          n.children =
            "<math xmlns='#{MATHML_NS}'><mn>#{n.children.to_xml}</mn></math>"
        end
      end

      include ::Metanorma::Standoc::Regex
    end
  end
end
