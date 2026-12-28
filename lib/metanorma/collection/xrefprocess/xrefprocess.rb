module Metanorma
  class Collection
    module XrefProcess
      class << self
        # xml.root["type"] = key # to force recognition of internal refs
        # bookmarks etc as new id elements introduced in Presentation XML:
        # add doc suffix
        # Run on Semantic XML
        def xref_preprocess(xml, isodoc)
          @isodoc = isodoc
          key = (0...8).map { rand(65..90).chr }.join # random string
          xml.root["type"] = key
          Util::anchor_id_attributes.each do |(tag_name, attr_name)|
              #tag_name == "xref" and tag_name = "fmt-xref"
            ::Metanorma::Collection::Util::add_suffix_to_attrs(
              xml, xml.root["document_suffix"], tag_name, attr_name, isodoc
            )
          end
          key
        end

        def ns(xpath)
          @isodoc.ns(xpath)
        end

        def xref_process(section, xml, key, ident, isodoc, presxml)
          @isodoc ||= isodoc
          svg_preprocess(section, Metanorma::Utils::to_ncname(ident), presxml)
          refs = eref_to_internal_eref(section, xml, key, presxml)
          refs += xref_to_internal_eref(section, xml, key, presxml)
          ins = new_hidden_ref(section)
          copied_refs = copy_repo_items_biblio(ins, section, xml)
          insert_indirect_biblio(ins, refs - copied_refs, key, xml)
        end

        def svg_preprocess(xml, doc_suffix, presxml)
          suffix = doc_suffix.nil? || doc_suffix.blank? ? "" : "_#{doc_suffix}"
          xml.xpath("//m:svg", "m" => "http://www.w3.org/2000/svg").each do |s|
            m = svgmap_wrap(s) or next
            svg_xrefs(s, m, suffix, presxml)
          end
          xml
        end

        def svgmap_wrap(svg)
          ret = svg.at("./ancestor::xmlns:svgmap") and return ret
          ret = svg.at("./ancestor::xmlns:figure") or return
          ret.wrap("<svgmap/>")
          svg.at("./ancestor::xmlns:svgmap")
        end

        def svg_xrefs(svg, svgmap, suffix, presxml)
          tag = presxml ? "fmt-xref" : "xref"
          svg.xpath(".//m:a", "m" => "http://www.w3.org/2000/svg").each do |a|
            /^#/.match? a["href"] or next
            a["href"] = a["href"].sub(/^#/, "")
            # same rule as Util.add_suffix_to_attrs: an anchor already ending
            # in the suffix was left unsuffixed, so its hotspot is too
            target = a["href"].end_with?(suffix) ? a["href"] : "#{a['href']}#{suffix}"
            svgmap << "<target href='#{a['href']}'>" \
              "<#{tag} target='#{target}'/></target>"
          end
        end

        def make_anchor(elem, anchor)
          elem.at(ns("./localityStack | ./locality")) and return
          elem.text.strip.empty? && elem.elements.empty? and elem << anchor
          elem <<
            "<localityStack><locality type='anchor'><referenceFrom>" \
              "#{anchor}</referenceFrom></locality></localityStack>"
        end

        def xref_to_internal_eref(section, xml, key, presxml)
          key or return [] # no sectionsplit, no playing with xrefs
          bibitems, indirect = xref_to_internal_eref_prep(section, xml)
          tag = presxml ? "fmt-xref" : "xref"
          section.xpath(ns("//#{tag}")).each_with_object({}) do |x, m|
            xref_prefix_key(x, key, indirect)
            x["bibitemid"] = x["target"]
            m[x["bibitemid"]] = true
            xref_to_internal_eref_anchor(x, bibitems,
                                         xml.root["document_suffix"], presxml)
          end.keys
        end

        def xref_to_internal_eref_prep(section, xml)
          bibitems = ::Metanorma::Collection::Util::gather_bibitems(section)
          indirect_bibitems = ::Metanorma::Collection::Util::gather_bibitems(xml)
            .select { |_, v| indirect_bib?(v) }
          [bibitems, indirect_bibitems]
        end

        def xref_to_internal_eref_anchor(xref, bibitems, document_suffix, presxml)
          t = xref["target"]
          key = xref["type"]
          if d = bibitems[t]&.at(ns("./docidentifier[@type = 'repository']"))
            m = %r{^([^/]+)}.match(d.text) and
              t.sub!(%r(#{m[0]}_), "")
          end
          key and t.sub!(%r{^#{key}_}, "")
          make_anchor(xref, t.sub(%r(_#{document_suffix}$), ""))
          xref.delete("target")
          xref.name = presxml ? "fmt-eref" : "eref"
        end

        def xref_prefix_key(xref, key, indirect)
          if b = indirect[xref["target"]]
            t = b.at(ns("./docidentifier[@type = 'repository']"))
            xref["type"] = t.text.sub(%r{/.*$}, "")
          elsif key
            xref["target"] = "#{key}_#{xref['target']}"
            xref["type"] = key
          end
        end

        def select_citation_uri(bib, lang)
          bib or return
          url = bib.at(ns("./uri[@type = 'citation']" \
                          "[@language = '#{lang}']")) ||
            bib.at(ns("./uri[@type = 'citation']"))
          url&.text
        end

        def eref_to_internal_eref(section, xml, key, presxml)
          bibitems, indirect, bibids, lang =
            eref_to_internal_eref_prep(section, xml, presxml)
          eref_to_internal_eref_select(section, xml, bibitems, presxml)
            .each_with_object([]) do |x, m|
              url = select_citation_uri(bibitems[x], lang)
              bibids[x]&.each do |e|
                e.at(ns("./localityStack | ./locality")) and next
                id = eref_to_internal_eref1(e, key, url, indirect, presxml) and m << id
              end
            end
        end

        def eref_to_internal_eref_prep(section, xml, presxml)
          bibitems = ::Metanorma::Collection::Util::gather_bibitems(xml)
            .delete_if { |_, v| internal_bib?(v) }
          indirect = ::Metanorma::Collection::Util::gather_bibitems(xml)
            .select { |_, v| indirect_bib?(v) }
          bibitemids = ::Metanorma::Collection::Util::gather_bibitemids(section, presxml)
          lang = xml.at(ns("//bibdata/language"))&.text || "en"
          [bibitems, indirect, bibitemids, lang]
        end

        def eref_to_internal_eref1(elem, key, url, indirect, presxml)
          if url
            elem.name = presxml ? "fmt-link" : "link"
            elem["target"] = url
            nil
          elsif !indirect[elem["bibitemid"]]
            nil
          else
            eref_to_internal_eref1_internal(elem, key, indirect)
          end
        end

        def eref_to_internal_eref1_internal(elem, key, indirect)
          t = elem["bibitemid"]
          if key
            t = "#{key}_#{t}"
            elem["type"] = key
          elsif d = indirect[t]&.at(ns("./docidentifier[@type = 'repository']"))
            m = %r{^([^/]+)}.match(d.text) and
              t.sub!(%r(#{m[0]}_), "")
          end
          make_anchor(elem, t)
          elem["bibitemid"]
        end

        def eref_to_internal_eref_select(section, _xml, bibitems, presxml)
          refs = ::Metanorma::Collection::Util::gather_bibitemids(section, presxml).keys
          refs.uniq.reject do |x|
            b = bibitems[x] and (indirect_bib?(b) || internal_bib?(b))
          end
        end

        def internal_bib?(bibitem)
          bibitem["type"] == "internal" ||
            bibitem.at(ns("./docidentifier[@type = 'repository']"))
        end

        def indirect_bib?(bibitem)
          a = bibitem.at(ns("./docidentifier[@type = 'repository']")) or
            return false
          %r{^current-metanorma-collection/}.match?(a.text) and return false
          a.text.include?("/")
        end

        # from standoc
        def new_hidden_ref(xmldoc)
          ins = xmldoc.at("//*[local-name()='bibliography']")
          ins ||= xmldoc.root.add_child("<bibliography/>").first
          ins.add_child("<references hidden='true' normative='false'/>").first
        end

        def copy_repo_items_biblio(ins, section, xml)
          bibitems = ::Metanorma::Collection::Util::gather_bibitems(section)
          repo_bibitems(xml).each_with_object([]) do |b, m|
            bibitems[b["id"]] or next
            # section.at("//*[@bibitemid = '#{b['id']}']") or next
            ins << b.dup
            m << b["id"]
          end
        end

        # The whole-document scans behind these two lookups run once per
        # section file during sectionsplit; their inputs (the member's
        # presentation XML) are read-only after xref_preprocess, so the
        # results memoize per document for the life of the node tree.
        # Keyed through a WeakMap: entries die with their documents.
        def repo_bibitems(xml)
          @repo_bibitems ||= ObjectSpace::WeakMap.new
          memo_mutex.synchronize do
            @repo_bibitems[xml] ||= xml.xpath(
              ns("//references/bibitem[docidentifier/@type = 'repository']"),
            )
          end
        end

        def internal_bibitems(xml)
          @internal_bibitems ||= ObjectSpace::WeakMap.new
          memo_mutex.synchronize do
            @internal_bibitems[xml] ||= begin
              bibitems = ::Metanorma::Collection::Util::gather_bibitems(xml)
              [bibitems.select { |_, v| internal_bib?(v) },
               bibitems.reject { |_, v| internal_bib?(v) }]
            end
          end
        end

        def memo_mutex
          @memo_mutex ||= Mutex.new
        end

        def insert_indirect_biblio(ins, refs, key, xml)
          refs.empty? and return
          internal, = internal_bibitems(xml)
          refs.compact.reject do |x|
            # external_bibitems[x.sub(/^#{key}_/, "")]
          end.each do |x|
            ins << if b = internal[x.sub(/^#{key}_/, "")]
                     b.dup.tap do |m|
                       m["id"] = x
                       # The anchor belongs to the original bibitem: the
                       # hidden copy is referenced by its new id, and a
                       # duplicated anchor fails id-uniqueness validation.
                       m.delete("anchor")
                     end
                   else new_indirect_bibitem(x, key)
                   end
          end
        end

        def new_indirect_bibitem(ident, prefix)
          <<~BIBENTRY
            <bibitem id="#{ident}" anchor="#{ident}" type="internal">
            <docidentifier type="repository">#{ident.sub(/^#{prefix}_/, "#{prefix}/")}</docidentifier>
            </bibitem>
          BIBENTRY
        end
      end
    end
  end
end
