require "marcel"

module Metanorma
  class Collection
    module Util
      # Minimal node carrying a fixed attribute hash for the
      # Metanorma::Standoc::Base attribute extractors below.
      class NodeAttr
        def initialize(options)
          @options = options
        end

        def attr(key)
          @options[key]
        end
      end

      class << self
        def mime_file_recognised?(filename)
          mime_type = Marcel::MimeType.for name: filename
          mime_type != "application/octet-stream"
        end

        def anchor_id_attributes
          Metanorma::Utils::anchor_attributes(presxml: true) +
            [%w(* id), %w(* anchor), %w(link bibitemid), %w(fmt-link bibitemid)]
        end

        def gather_bibitems(xml)
          xml.xpath("//xmlns:bibitem[@id]").each_with_object({}) do |b, m|
            id = b["anchor"] || b["id"]
            if m[id]
              b.remove
              next
              # we can't update duplicate bibitem, processing updates wrong one
            else
              m[id] = b
            end
          end
        end

        def gather_bibitemids(xml, presxml)
          xml.xpath("//*[@bibitemid]").each_with_object({}) do |e, m|
            presxml && %w(xref eref link).include?(e.name) and next
            m[e["bibitemid"]] ||= []
            m[e["bibitemid"]] << e
          end
        end

        def gather_citeases(xml, presxml)
          xml.xpath("//*[@citeas]").each_with_object({}) do |e, m|
            presxml && %w(xref eref link).include?(e.name) and next
            k = key(e["citeas"])
            m[k] ||= []
            m[k] << e
          end
        end

        # Skip SVGs, they are processed by Vectory::SvgDocument#suffix_ids
        def add_suffix_to_attrs(doc, suffix, tag, attr, isodoc)
          (suffix.nil? || suffix.empty?) and return
          doc.xpath(isodoc.ns("//#{tag}[@#{attr}][not(ancestor-or-self::*[local-name()='svg'])]")).each do |elem|
            # doc.xpath(isodoc.ns("//#{tag}[@#{attr}]")).each do |elem|
            a = elem.attributes[attr].value
            /_#{suffix}$/.match?(a) or
              elem.attributes[attr].value = "#{a}_#{suffix}"
          end
        end

        # Re-key an attribute value from one document suffix to another:
        # a value ending "_#{from}" keeps its base and ends "_#{to}"
        # instead, and a value carrying neither suffix gets "_#{to}".
        # Mirror of add_suffix_to_attrs for documents whose ids were keyed
        # by a previous build's suffix.
        def swap_suffix_to_attrs(doc, suffixes, tag, attr, isodoc)
          from, to = suffixes
          suffix_swap?(from, to) or return
          doc.xpath(isodoc.ns("//#{tag}[@#{attr}]" \
                              "[not(ancestor-or-self::*[local-name()='svg'])]"))
            .each do |elem|
            a = elem.attributes[attr].value
            elem.attributes[attr].value = swap_suffix_value(a, from, to)
          end
        end

        def swap_suffix_value(value, from, to)
          value = value.sub(/_#{Regexp.escape(from)}\z/, "")
          /_#{Regexp.escape(to)}$/.match?(value) or value = "#{value}_#{to}"
          value
        end

        # Re-key id references in CSS (style attributes and style elements,
        # outside SVGs) from one document suffix to another. Mirror of
        # update_ids_css for documents keyed by a previous build's suffix.
        def swap_ids_css(document, ids, from, to)
          suffix_swap?(from, to) or return
          document.xpath(".//m:style[not(ancestor::i:svg)]",
                         "m" => SVG_NS, "i" => SVG_NS).each do |s|
            s.children = swap_ids_css_string(s.children.to_xml, ids, from, to)
          end
          document.xpath(".//*[@style][not(ancestor::i:svg)]",
                         "i" => SVG_NS).each do |s|
            s["style"] = swap_ids_css_string(s["style"], ids, from, to)
          end
        end

        # Re-key id references inside a string: every "<id>_#{from}" token
        # whose base is a known id (in "#id" url references, "[id='…']"
        # selectors, or bare attribute values) becomes "<id>_#{to}".
        # Single pass over the string; `ids` maps base ids to true.
        def swap_ids_css_string(style, ids, from, to)
          return style unless style.include?("_#{from}")

          from_re = Regexp.escape(from)
          style.gsub(%r(\b([\w.:-]+)_#{from_re}\b)) do
            base = Regexp.last_match(1)
            ids.include?(base) or next Regexp.last_match(0)
            "#{base}_#{to}"
          end
        end

        # Re-key standalone SVG ids and their internal CSS from one
        # document suffix to another. Mirror of the Vectory leg of
        # url_in_css_styles for documents keyed by a previous build.
        def swap_svg_ids(doc, ids, from, to)
          suffix_swap?(from, to) or return
          doc.xpath("//i:svg[not(ancestor::*[local-name()='svgmap'])]",
                    "i" => SVG_NS).each do |svg|
            swap_svg_ids1(svg, ids, from, to)
          end
        end

        def swap_svg_ids1(svg, ids, from, to)
          svg.xpath(". | .//*[@*]").each do |n|
            n.attribute_nodes.each do |x|
              x.value = swap_ids_css_string(x.value, ids, from, to)
            end
          end
          swap_svg_css(svg, ids, from, to)
        end

        def swap_svg_css(svg, ids, from, to)
          svg.xpath(".//m:style", "m" => SVG_NS).each do |st|
            st.children = swap_ids_css_string(st.children.to_xml, ids,
                                              from, to)
          end
          svg.xpath(".//*[@style]").each do |n|
            n["style"] = swap_ids_css_string(n["style"], ids, from, to)
          end
        end

        def suffix_swap?(from, to)
          !(from.nil? || from.empty? || from == to)
        end

        def hash_key_detect(directives, key, variable)
          c = directives.detect { |x| x.key == key } or
            return variable
          c.value
        end

        def rel_path_resolve(dir, path)
          path.nil? and return path
          path.empty? and return path
          p = Pathname.new(path)
          p.absolute? ? path : File.join(dir, path)
        end

        def hide_refs(docxml)
          p = "//xmlns:references[xmlns:bibitem]" \
              "[not(./xmlns:bibitem[not(@hidden) or @hidden = 'false'])]"
          docxml.xpath(p).each do |f|
            f["hidden"] = "true"
          end
        end

        def key(ident)
          @c ||= HTMLEntities.new
          @c.decode(ident).gsub(/(\p{Zs})+/, " ")
        end

        # Substitute special strings in filename patterns. Single source for
        # both FileLookup#substitute_filename_pattern and sectionsplit.
        # @param pattern [String] filename pattern with placeholders
        # @param options [Hash] substitution values:
        #   :document_num, :basename, :basename_legacy, :sectionsplit_num
        def substitute_filename_pattern(pattern, options = {})
          pattern or return pattern
          subs = { "{document-num}" => options[:document_num],
                   "{basename}" => options[:basename],
                   "{basename_legacy}" => options[:basename_legacy],
                   "{sectionsplit-num}" => options[:sectionsplit_num] }
          subs.each_with_object(pattern.dup) do |(token, val), result|
            val and result.gsub!(token, val.to_s)
          end
        end

        def taste2flavor(taste)
          ::Metanorma::Core::FlavorLoader.taste2flavor(taste)
        end

        # The Asciidoctor backend the flavor converts through: its
        # processor's declared backend (a direct flavor may share its
        # base's converter, e.g. OIML over ISO), else the flavor name.
        def flavor_backend(flavor)
          ::Metanorma::Core::FlavorLoader.asciidoctor_backend(flavor)
        end

        def taste2isodoc_attrs(taste, format)
          sym = taste.to_sym
          if Metanorma::TasteRegister.instance.aliases[sym]
            return Metanorma::TasteRegister.isodoc_attrs(sym, format)
          end

          base = processor_flavor_data(sym) or return {}
          isodoc_attrs_from_base(base, format)
        end

        def taste2coverpage_pdf_portfolio(taste)
          base = taste_base(taste) or return nil
          ret = base.config.base_override&.filename_attributes
            &.coverpage_pdf_portfolio or return
          File.join(base.directory, ret)
        end

        # The taste-shaped configuration data for a taste or direct
        # flavor: a registered taste's Taste::Base, or a direct flavor
        # processor's +flavor_data+ (e.g. OIML's config.yaml-backed data).
        def taste_base(taste)
          sym = taste.to_sym
          if Metanorma::TasteRegister.instance.aliases[sym]
            Metanorma::TasteRegister.get(sym)
          else
            processor_flavor_data(sym)
          end
        end

        def processor_flavor_data(taste)
          processor = Metanorma::Registry.instance.find_processor(taste.to_sym)
          return nil unless processor.respond_to?(:flavor_data)

          processor.flavor_data
        end

        # The format-specific converter attributes a taste-shaped
        # configuration contributes: its override attributes run through
        # the Standoc::Base extractors.
        def isodoc_attrs_from_base(base, format)
          require "metanorma-standoc" unless defined?(::Metanorma::Standoc::Base)
          extractor_class = Class.new do
            include ::Metanorma::Standoc::Base

            def initialize(attrs_hash)
              @attrs_hash = attrs_hash
              @htmltoclevels = @doctoclevels = @pdftoclevels = nil
              @tocfigures = @toctables = @tocrecommendations = nil
              @tocexamples = nil
              @localdir = Dir.pwd
            end

            def create_node
              Metanorma::Collection::Util::NodeAttr.new(@attrs_hash)
            end

            def i18nyaml_path(node)
              node.attr("i18nyaml")
            end

            def relaton_render_path(node)
              node.attr("relaton-render-config")
            end
          end
          _, overrides = base.build_all_attribute_overrides([])
          attrs_hash = overrides.each_with_object({}) do |attr_str, hash|
            if attr_str =~ /^:([^:]+):\s*(.*)$/
              hash[$1] = $2
            end
          end
          helper = extractor_class.new(attrs_hash)
          node = helper.create_node
          case format
          when :html then helper.html_extract_attributes(node)
          when :pdf then helper.pdf_extract_attributes(node)
          when :doc then helper.doc_extract_attributes(node)
          else {}
          end
        end

        SVG_NS = "http://www.w3.org/2000/svg".freeze

        # update relative URLs, url(#...), in CSS in @style attrs (incl. SVG),
        # and in include SVG url(#..) attrs,
        # not processed already by add_suffix_to_attrs
        def url_in_css_styles(doc, ids, document_suffix)
          update_ids_css(doc.root, ids, document_suffix)
          # svgmap SVGs are owned by Vectory::SvgMapping, which applies the
          # same suffix itself; suffixing them here would double it. Only
          # standalone SVGs need the suffix from this pass.
          doc.xpath("//i:svg[not(ancestor::*[local-name()='svgmap'])]",
                    "i" => SVG_NS).each do |s|
            svg = Vectory::SvgDocument.new(s.to_xml)
            svg.suffix_ids(document_suffix)
            # suffix_ids mutates SvgDocument's own parse; write the
            # suffixed SVG back into the tree, or the suffix is lost
            s.replace(svg.content)
          end
        end

        # replicates Vectory update_ids_css, but skips over svgs,
        # which are processed separately by Vectory::SvgDocument#suffix_ids
        def update_ids_css(document, ids, suffix)
          suffix = sprintf("%09d", suffix) if suffix.is_a?(Integer)
          document.xpath(".//m:style[not(ancestor::i:svg)]",
                         "m" => SVG_NS, "i" => SVG_NS).each do |s|
            s.children = update_ids_css_string(s.children.to_xml, ids, suffix)
          end
          document.xpath(".//*[@style][not(ancestor::i:svg)]",
                         "i" => SVG_NS).each do |s|
            s["style"] = update_ids_css_string(s["style"], ids, suffix)
          end
        end

        # Updates ID references in a CSS style string.
        # Replicates Vectory update_ids_css_string
        def update_ids_css_string(style, ids, suffix)
          # a document has thousands of ids and most styles name none, so
          # only build the patterns for an id the style actually contains
          return style unless style.include?("#") || style.include?("[")

          ids.each do |i|
            next unless style.include?(i)

            style = style.gsub(%r[##{i}\b],
                               sprintf("#%<id>s_%<suffix>s", id: i,
                                                             suffix: suffix))
              .gsub(%r(\[id\s*=\s*['"]?#{i}['"]?\]),
                    sprintf("[id='%<id>s_%<suffix>s']", id: i,
                                                        suffix: suffix))
          end
          style
        end

        #           doc.xpath("//*[@style]").each do |s|
        #             s["style"] = url_in_css_styles1(s["style"], document_suffix)
        #           end
        #           doc.xpath("//i:svg//i:style", "i" => "http://www.w3.org/2000/svg")
        #             .each do |s|
        #               s.children = url_in_css_styles1(s.text, document_suffix)
        #           end
        #
        #         # KILL
        #         def url_in_css_styles1(style, document_suffix)
        #           style.gsub(%r{url\(#([^()]+)\)}, "url(#\\1_#{document_suffix})")
        #         end

        # The flavor's presentation XML converter (+presxml: true+), or the
        # collection's metadata converter ({MetadataConverter}) otherwise.
        # Neither goes through an HTML engine: the collection reads
        # docids and metadata, it does not render HTML with the converter.
        def load_isodoc(flavor, presxml: false)
          presxml or return metadata_converter(flavor)

          Metanorma::Core::Isodoc.resolve_converter(flavor, presxml: true)
        end

        # As {load_isodoc}, initialised for +lang+/+script+ and primed with
        # the collection manifest's metadata (+xml+).
        #
        # The collection renderer calls #info, #docid_prefix,
        # #populate_template and #parse on the non-presxml converter. The
        # document HTML engine does not implement them; they live on
        # IsoDoc::Convert, so {MetadataConverter} serves them.
        def isodoc_create(flavor, lang, script, xml, presxml: false)
          Metanorma::Core::Isodoc.init(load_isodoc(flavor, presxml: presxml),
                                       lang: lang, script: script, xml: xml)
        end

        def metadata_converter(flavor)
          Metanorma::Core::FlavorLoader.load_flavor(flavor)
          require_relative "metadata_converter"
          MetadataConverter.new({})
        end

        # Dummy asciidoc header used by the prefatory-content parse so we
        # can run Asciidoctor against arbitrary text. If +docidentifier+
        # is supplied, it is injected as +:docidentifier:+ so the flavor
        # processor's metadata_id has a real value to put into the
        # bibdata, instead of falling back to its (Liquid-templated)
        # docid_template. This prevents the prefatory parse from feeding
        # an unresolved Liquid template through Relaton/pubid in flavors
        # whose relaton-* gem eagerly parses the docidentifier in
        # content= (issue #558).
        def asciidoc_dummy_header(docidentifier: nil)
          attrs = docidentifier ? ":docidentifier: #{docidentifier}\n" : ""
          "= X\nA\n#{attrs}\n"
        end

        def xml_to_temp(xml, filename, suffix)
          file = Tempfile.new([filename, suffix])
          file.write(xml.to_xml(indent: 0))
          file.close
          [file, file.path]
        end
      end
    end
  end
end
