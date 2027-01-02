module Metanorma
  module Standoc
    module Bibdata
      def bibdata_cleanup(xmldoc)
        bibdata_anchor_cleanup(xmldoc)
        bibdata_docidentifier_cleanup(xmldoc)
        bibdata_embed_hdr_cleanup(xmldoc) # feeds bibdata_embed_id_cleanup
        bibdata_embed_id_cleanup(xmldoc)
        biblio_indirect_erefs(xmldoc, @internal_eref_namespaces&.uniq)
        coverpage_images(xmldoc)
        bibdata_empty_contribs(xmldoc)
      end

      def coverpage_images(xmldoc)
        %w(coverpage-image innercoverpage-image tocside-image
           backpage-image).each do |n|
             xmldoc.xpath("//bibdata/ext/#{n}").each do |x|
               ins = add_misc_container(xmldoc)
               ins << "<presentation-metadata><#{n}>" \
                      "#{x.remove.children.to_xml}</#{n}>" \
                      "</presentation-metadata>"
             end
           end
      end

      def bibdata_anchor_cleanup(xmldoc)
        xmldoc.xpath("//bibdata//bibitem | //bibdata//note").each do |b|
          b.delete("id")
          b.delete("anchor")
        end
      end

      def bibdata_docidentifier_cleanup(xmldoc)
        ins = xmldoc.at("//bibdata/docidentifier")
        xmldoc.xpath("//bibdata/docidentifier").each_with_index do |b, i|
          i.zero? and next
          ins.next = b.remove
          ins = ins.next
        end
      end

      def gather_indirect_erefs(xmldoc, prefix)
        xmldoc.xpath("//eref[@type = '#{prefix}']")
          .each_with_object({}) do |e, m|
          e.delete("type")
          m[e["bibitemid"]] = true
        end.keys
      end

      def insert_indirect_biblio(xmldoc, refs, prefix)
        i = xmldoc.at("bibliography") or
          xmldoc.root << "<bibliography/>" and i = xmldoc.at("bibliography")
        i = i.add_child("<references hidden='true' normative='false'/>").first
        refs.each do |x|
          i << <<~BIB
            <bibitem anchor="#{x}" #{add_id_text} type="internal">
            <docidentifier type="repository">#{x.sub(/^#{prefix}_/, "#{prefix}/")}</docidentifier>
            </bibitem>
          BIB
        end
      end

      def indirect_eref_to_xref(eref, ident, id_map = nil)
        loc = eref.at("./localityStack[locality[@type = 'anchor']]") ||
          eref.at("./locality[@type = 'anchor']")
        loc = loc&.remove&.text || ident
        eref.name = "xref"
        eref.delete("bibitemid")
        eref.delete("citeas")
        eref["target"] = loc
        if id_map
          id_map.has_key?(loc) and return
        else
          eref.document.at("//*[@anchor = '#{loc}']") and return
        end

        eref.children = %(** Missing target #{loc})
        eref["target"] = ident
      end

      def resolve_local_indirect_erefs(xmldoc, refs, prefix)
        id_map, eref_map = resolve_local_indirect_erefs_prep(xmldoc)
        refs.each_with_object([]) do |r, m|
          id = r.sub(/^#{prefix}_/, "")
          if id_map[id]&.at("./ancestor-or-self::*[@type = '#{prefix}']")
            eref_map[r]&.each do |e|
              indirect_eref_to_xref(e, id, id_map)
            end
          else m << r
          end
        end
      end

      def resolve_local_indirect_erefs_prep(xmldoc)
        # Pre-index elements by anchor
        # (which is what bibitemid currently points to)
        id_map = xmldoc.xpath("//*[@anchor]")
          .each_with_object({}) do |node, map|
          map[node["anchor"]] = node
        end
        # Pre-index all <eref> elements by bibitemid
        eref_map = xmldoc.xpath("//eref[@bibitemid]")
          .group_by { |e| e["bibitemid"] }
        [id_map, eref_map]
      end

      def biblio_indirect_erefs(xmldoc, prefixes)
        prefixes&.each do |prefix|
          refs = gather_indirect_erefs(xmldoc, prefix)
          refs = resolve_local_indirect_erefs(xmldoc, refs, prefix)
          refs.empty? and next
          insert_indirect_biblio(xmldoc, refs, prefix)
        end
      end

      def bibdata_embed_hdr_cleanup(xmldoc)
        (@embed_hdr.nil? || @embed_hdr.empty?) and return
        xmldoc.at("//bibdata") << "<relation type='derivedFrom'>" \
                                  "#{hdr2bibitem(@embed_hdr.first)}</relation>"
      end

      def hdr2bibitem(hdr)
        converted = @conv.isolated_model_convert(
          hdr[:text], backend: hdr2bibitem_type(hdr),
          header_footer: true, as_document: true,
        )
        b = if converted.respond_to?(:at)
              converted.at("//xmlns:bibdata")
            else
              Moxml.parse(converted).at("//xmlns:bibdata")
            end
        b.name = "bibitem"
        b.delete("type")
        embed_recurse(b, hdr)
        b.to_xml
      end

      def hdr2bibitem_type(hdr)
        m = /:mn-document-class: (\S+)/.match(hdr[:text])
        if m then m[1].to_sym
        else Processor.new.converter_backend
          # don't want processor() : we will leave embedded headers as standoc,
          # not local flavour
        end
      end

      def embed_recurse(bibitem, node)
        node[:child].map { |x| hdr2bibitem(x) }.each do |x|
          bibitem << "<relation type='derivedFrom'>#{x}</relation>"
        end
      end

      def bibdata_embed_id_cleanup(xmldoc)
        @embed_id.nil? and return
        bibdata = xmldoc.at("//bibdata")
        @embed_id.each do |d|
          bibdata = bibdata.at("./relation[@type = 'derivedFrom']/bibitem")
          ident = bibdata.at("./docidentifier[@primary = 'true']") ||
            bibdata.at("./docidentifier")
          xmldoc.xpath("//xref[@target = '#{d}'][normalize-space(.//text()) = '']")
            .each do |x|
            x << ident.text
          end
        end
      end

      def ext_contributor_cleanup(xmldoc)
        t = xmldoc.xpath("//metanorma-extension/clause/title").detect do |x|
          x.text.strip.casecmp("contributor metadata").zero?
        end or return
        a = t.at("../sourcecode") or return
        ins = xmldoc.at("//bibdata/contributor[last()]")
        yaml = yaml_deep_stringify_dates(YAML.safe_load(a.text, permitted_classes: [Date]))
        ext_contributors_process(yaml, ins)
      end

      def yaml2relaton(yaml, amend = nil)
        r = YAML.safe_load(yaml.to_yaml, permitted_classes: [Date],
                                         symbolize_names: true)
        h = Relaton::Bib::HashParserV1.hash_to_bib(r)
        b = Relaton::Bib::ItemData.new(**h).to_xml
        amend and b.sub!("</bibitem>", "#{amend}</bibitem>")
        b
      end

      def ext_contributors_process(yaml, ins)
        yaml.is_a?(Hash) && !yaml["contributor"] and yaml = [yaml]
        yaml.is_a?(Array) and yaml = { "contributor" => yaml }
        yaml["contributor"].each { |c| c["role"] ||= { "type" => "author" } }
        r = yaml2relaton(yaml)
        Moxml.parse(r).xpath("//contributor").reverse_each do |c|
          ins.next = c
        end
      end

      def bibdata_published(xmldoc)
        ins = add_misc_container(xmldoc)
        ins ||= add_misc_container(xmldoc)
        ins.at("./semantic-metadata/stage-published") and return
        # Absolute path: the sectioned assembly nests bibdata one level
        # deeper than the classic document, so a root-relative lookup
        # misses the stage and stage-published resolves "false"
        # (metanorma-standoc#1290). The absolute form finds both shapes.
        p = published_base?(xmldoc.at("//bibdata/status/stage")&.text, xmldoc)
        ins << <<~XML
          <semantic-metadata><stage-published>#{p}</stage-published></semantic-metadata>
        XML
      end

      def published_base?(stage, xmldoc)
        if @stage_published
          @stage_published == "true"
        else !draft_stage?(stage, xmldoc)
        end
      end

      # Is the stage a draft (unpublished) stage? Overridable seam for
      # flavours whose stage repertoires are not the binary
      # published/unpublished; the :docstage-published: document
      # attribute (@stage_published, above) trumps it either way.
      def draft_stage?(stage, xmldoc)
        !published?(stage, xmldoc)
      end

      def published?(stage, _xmldoc)
        stage.to_s.casecmp("published").zero?
      end

      # allows us to deal with doc relation localities,
      # temporarily stashed to "bpart"
      def bpart_cleanup(xmldoc)
        xmldoc.xpath("//relation/bpart").each do |x|
          extract_localities(x)
          x.replace(x.children)
        end
      end

      def bibdata_empty_contribs(xmldoc)
        xmldoc.xpath("//bibdata//contributor").each do |c|
          p = c.at("./person | ./organization")
          p.nil? || p.text.strip.empty? and c.remove
        end
      end

      # (e.g. in ISO, reformatting identifier)
      def docidentifier_cleanup(xmldoc); end
    end
  end
end
