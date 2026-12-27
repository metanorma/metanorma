require "moxml"

module Metanorma
  class Collection
    class Renderer
      # Resolves references to other files in the collection. Three routines:
      # 1. Eref to a document that has been split into multiple documents
      # (sectionsplit) are resolved to direct eref to the split document
      # 2. Indirect erefs to a file anchor in an unknown file in the collection
      # (bibitem[@type = 'internal'] ) are resolved to direct eref to the
      # containing document
      # 3. Direct erefs to other files in collection
      # (repo(current-metanorma-collection/x) are resolved to hyperlinks
      # @param file [String] XML content
      # @param identifier [String] docid
      # @param internal_refs [Hash{String=>Hash{String=>String}] schema name to
      #   anchor to filename
      # @return [String] XML content
      # Each pass below mutates the SAME Nokogiri tree in place; the inline
      # comments state the post-condition each pass guarantees on exit. The
      # contract between passes is "the tree is now in state X" -- there is no
      # intermediate typed representation, so the ordering is load-bearing.
      # `sso` truthy (sectionsplit_output) => `xml` is Presentation XML and the
      # semantic-only passes are skipped; otherwise `xml` is Semantic XML.
      # See the pipeline map in the collection architecture review plan.
      def update_xrefs(file, docid, internal_refs)
        xml, sso = update_xrefs_prep(file, docid)
        # post: repository docidentifiers supplied on bibitems naming a
        # collection file; `sso` resolved (Presentation vs Semantic).
        @nested || sso || @reinflate or
          Metanorma::Collection::XrefProcess::xref_process(xml, xml, nil, docid,
                                                           @isodoc, sso)
        # post (semantic only): intra-doc xref/eref turned into internal erefs;
        # repo bibitems copied; indirect bibliography inserted. The
        # indirect-reference state is a per-member memo (not renderer
        # instance state): members run concurrently on the render pool, and
        # a shared memo would let one member's reset drop another member's
        # already-updated-anchor guards mid-pass.
        @nested or update_indirect_refs_to_docs(xml, docid, internal_refs, sso)
        # post: bibitem[@type='internal'] anchors resolved to the containing
        # collection document.
        if sso || !@reinflate
          @files.add_document_suffix(docid, xml)
        elsif @nested
          # Reinflated sectionsplit: the split's Presentation XML was
          # generated from stored XMLs whose ids carry the staging build's
          # suffix, while this render's cross-reference passes compose
          # anchors from this render's identifiers. Re-key the split
          # documents to this render's suffix, so section-page ids equal
          # the link anchors; non-split stored members keep their stored
          # ids untouched. (@nested is the pre-split sectionsplit pass;
          # the render loop's own pass over a sectionsplit parent is
          # discarded, so it needs no suffix handling.)
          #
          # The svg hotspot hrefs inside SVGs are not ids, so the swap does
          # not cover them; capture the stored suffix here so the svgmap
          # stages (svg.rb) can strip it from those hrefs too.
          s = xml.root["document_suffix"]
          @svgmap_stored_suffix = s && !s.empty? ? s : nil
          @files.swap_document_suffix(docid, xml)
        end
        # post: every @id/@anchor namespaced with this doc's NCName suffix, so
        # concatenated documents do not collide.
        @nested or update_sectionsplit_refs_to_docs(xml, docid, internal_refs,
                                                    sso)
        # post: erefs targeting a sectionsplit document point at the specific
        # split section file that holds the anchor.
        update_direct_refs_to_docs(xml, docid, sso)
        # post: repo(current-metanorma-collection/x) bibitems replaced in situ
        # with resolved bibdata + citation URI; their erefs become hyperlinks.
        ::Metanorma::Collection::Util::hide_refs(xml)
        # post: references containers with only hidden bibitems flagged hidden.
        sso and eref2link(xml, sso)
        # svgmap_resolve hands back the tree Vectory rebuilt; keep it.
        #
        # Skipped only under @nested (the split sections run it in their own
        # render). It runs on EVERY other pass -- staging (which stores the
        # Vectory-processed tree, the contract the incremental and
        # anchor-agreement specs pin) and reinflate alike: skipping it under
        # reinflate is metanorma#656 (42 of 43 annex pages lost their
        # EXPRESS-G figures; 3,692 section-to-section fragment links dead).
        # Processing an already-processed stored tree at reinflate would
        # double-render extracted copies and remap hotspots onto dead semx
        # companions; the svg.rb stages handle both (unresolved semx
        # companions are dropped so the bare semantic target survives, and
        # Stage 1b/5 re-key targets and hotspot hrefs onto the member pages
        # carrying the declarations).
        xml = svgmap_resolve(xml, docid, sso) unless @nested
        xml.to_xml
      end

      ## sso (sectionsplit_output) truthy => Presentation XML, else Semantic.
      ## This is the single discriminator that decides which grammar `xml`
      ## carries and therefore which passes in update_xrefs run.
      def update_xrefs_prep(file, docid)
        docxml = if file.is_a?(String)
                   Moxml.parse(file, adapter: :nokogiri, strict: false).native
                 else
                   file
                 end
        supply_repo_ids(docxml)
        sso = @files.get(docid, :sectionsplit_output)
        [docxml, sso]
      end

      def update_sectionsplit_refs_to_docs(docxml, docid, internal_refs,
presxml)
        Util::gather_citeases(docxml, presxml).each do |k, v|
          (@files.get(k) && @files.get(k, :sectionsplit)) or next
          opts = { key: @files.get(k, :indirect_key),
                   source_suffix: docxml.root["document_suffix"],
                   target_suffix: @files.get(k, :document_suffix) }
          refs = v.each_with_object({}) do |eref, m|
            update_sectionsplit_eref_to_doc(eref, internal_refs, m, opts)
          end
          add_hidden_bibliography(docxml, refs, docid)
        end
      end

      ANCHOR_XPATH = "xmlns:locality[@type = 'anchor']/xmlns:referenceFrom"
        .freeze

      def update_sectionsplit_eref_to_doc(eref, internal_refs, doclist, opts)
        a = eref.at("./xmlns:localityStack/#{ANCHOR_XPATH}") or return
        doc = internal_refs[opts[:key]]["#{a.text}_#{opts[:target_suffix]}"]
        bibitemid = Metanorma::Utils::to_ncname("#{doc}_#{opts[:source_suffix]}")
        eref["bibitemid"] = bibitemid
        doclist[bibitemid] ||= doc
        doclist
      end

      BIBITEM_NOT_REPO_XPATH = <<~XPATH.strip
        //bibitem[not(ancestor::bibitem)][not(ancestor::bibdata)][not(./docidentifier[@type = 'repository'])]
      XPATH
      Ractor.make_shareable(BIBITEM_NOT_REPO_XPATH)

      def supply_repo_ids(doc)
        doc.xpath(ns(BIBITEM_NOT_REPO_XPATH)).each do |b|
          b.xpath(ns("./docidentifier")).each do |docid|
            id = @isodoc.docid_prefix(docid["type"], docid.children.to_xml)
            @files.get(id) or next
            @files.get(id, :indirect_key) and next # will resolve as indirect key
            docid.next = docid_xml(id)
          end
        end
      end

      # repo(current-metanorma-collection/ISO 17301-1:2016)
      # replaced by bibdata of "ISO 17301-1:2016" in situ as bibitem.
      # Any erefs to that bibitem id are replaced with relative URL
      # Preferably with anchor, and is a job to realise dynamic lookup
      # of localities.
      def update_direct_refs_to_docs(xml, identifier, presxml)
        erefs, erefs_no_anchor, anchors, erefs1 =
          update_direct_refs_to_docs_prep(xml, presxml)
        x = xml.xpath(ns("//bibitem")) - xml.xpath(ns("//bibdata//bibitem"))
        x.each do |b|
          docid = b.at(ns("./docidentifier[@type = 'repository']")) or next
          strip_unresolved_repo_erefs(identifier, docid, erefs1, b) or next
          update_bibitem(b, identifier)
          docid = docid_to_citeas(b) or next
          erefs[docid] and
            update_anchors(b, docid, erefs[docid], erefs_no_anchor[docid],
                           anchors[docid])
        end
      end

      # Hash(docid) of arrays
      def update_direct_refs_to_docs_prep(docxml, presxml)
        erefs = Util::gather_citeases(docxml, presxml)
        no_anchor = erefs.keys.each_with_object({}) { |k, m| m[k] = [] }
        anchors = erefs.keys.each_with_object({}) { |k, m| m[k] = [] }
        erefs.each do |k, v|
          v.each do |e|
            if loc = e.at(".//#{ANCHOR_XPATH}") then anchors[k] << loc
            else no_anchor[k] << e
            end
          end
        end
        [erefs, no_anchor, anchors, Util::gather_bibitemids(docxml, presxml)]
      end

      # strip erefs if they are repository erefs, but do not point to a document
      # within the current collection. This can happen if a collection consists
      # of many documents, but not all are included in the current collection.
      # Do not do this if this is a sectionsplit collection or a nested manifest.
      # Return false if bibitem is not to be further processed
      def strip_unresolved_repo_erefs(_document_id, bib_docid, erefs, bibitem)
        if %r{^current-metanorma-collection/(?!Missing:)}.match?(bib_docid.text)
          # Isolated build: keep the cross-document ref as a stub (its bibitemid
          # and repository docidentifier intact) for a later reinflation pass to
          # relink, rather than resolving it now against an absent target.
          @preserve_unresolved and return false
          return true
        end
        @nested and return false
        erefs[bibitem["id"]]&.each { |x| x.parent and strip_eref(x) }
        false
      end

      # Resolve erefs to a container of ids in another doc,
      # to an anchor eref (direct link)
      def update_indirect_refs_to_docs(docxml, _docid, internal_refs, presxml)
        f, memo = update_indirect_refs_prep(docxml, presxml)
        internal_refs.each do |schema, ids|
          add_suffix = memo[:doc_suffix] && memo[:doc_type] &&
          memo[:doc_type] != schema
          ids.each do |id, file|
            f[file] ||= { url: @files.url?(file),
                          parentid: @files.get(file) && @files.get(file,
                                                                   :parentid) }
            k = indirect_ref_key(memo, schema, id, add_suffix)
            update_indirect_refs_to_docs1(f[file], k, file, memo)
          end
        end
      end

      # Prepares the per-member indirect-reference pass: the file container
      # plus a memo hash carrying the pre-gathered bibitems and erefs, the
      # document suffix/type, the schema/id key cache, and the
      # already-updated-anchor guards. The memo is a local rather than
      # renderer instance state, so members on the render pool cannot reset
      # each other's state mid-pass.
      def update_indirect_refs_prep(docxml, presxml)
        memo = { updated_anchors: {}, indirect_keys: {}, prefixes: {},
                 bibitems: Util::gather_bibitems(docxml),
                 erefs: Util::gather_bibitemids(docxml, presxml),
                 doc_suffix: docxml.root["document_suffix"],
                 doc_type: docxml.root["type"] }
        [{}, memo]
      end

      def indirect_ref_key(memo, schema, id, add_suffix)
        prefix = memo[:prefixes][schema] ||= "#{schema}_"
        id.to_s.start_with?(prefix) and return id
        keys = memo[:indirect_keys]
        x = keys.dig(schema, id) and return x
        keys[schema] ||= {}
        keys[schema][id] = if add_suffix
                             "#{schema}_#{id}_#{memo[:doc_suffix]}"
                           else
                             "#{schema}_#{id}"
                           end
      end

      def update_indirect_refs_to_docs1(filec, key, file, memo)
        memo[:erefs][key]&.each do |e|
          e["citeas"] = file
          update_indirect_refs_to_docs_anchor(e, file, filec[:url],
                                              filec[:parentid], memo)
        end
        update_indirect_refs_to_docs_docid(memo[:bibitems][key], file)
      end

      def update_indirect_refs_to_docs_anchor(eref, file, url, parentid, memo)
        a = eref.at(".//#{ANCHOR_XPATH}") or return
        parentid and file = "#{parentid}_#{file}"
        existing = a.text
        anchor = if url then existing
                 else indirect_ncname(memo, existing, file)
                 end
        memo[:updated_anchors][existing] or a.children = anchor
        memo[:updated_anchors][anchor] = true
      end

      # The NCName anchor binding an eref's existing anchor text to its
      # target file, memoised in the member pass's key cache.
      def indirect_ncname(memo, existing, file)
        keys = memo[:indirect_keys][existing] ||= {}
        keys[file] ||= Metanorma::Utils::to_ncname("#{existing}_#{file}")
      end

      def update_indirect_refs_to_docs_docid(bib, file)
        docid = bib&.at(ns("./docidentifier[@type = 'repository']")) or return
        docid.children = "current-metanorma-collection/#{file}"
        docid.previous =
          "<docidentifier type='metanorma-collection'>#{file}</docidentifier>"
      end

      # bottleneck
      def update_anchors(bib, docid, erefs, erefs_no_anchor, erefs_anchors)
        @files.get(docid) or error_anchor(erefs, docid)
        has_anchors, url, ncn_docid = update_anchors_prep(docid)
        concat = {} # per-member memo, as with the indirect-reference pass
        erefs_no_anchor.each do |e|
          update_anchor_create_loc(bib, e, docid)
        end
        !url && has_anchors or return
        erefs_anchors.each do |e|
          update_anchors1(concat, docid, ncn_docid, e)
        end
      end

      # Rewrite an eref's anchor to the id it carries inside the collection:
      # the prefixed form ("#{docid}_#{anchor}") or the suffixed form
      # ("#{anchor}_#{docid}") that add_document_suffix gives
      # documents-inline members. Left unchanged when neither exists.
      def update_anchors1(concat, docid, ncn_docid, anchor)
        text = anchor.text
        concat.key?(text) or
          concat[text] = collection_anchor(docid, ncn_docid, text)
        concat[text] and anchor.content = concat[text]
      end

      def collection_anchor(docid, ncn_docid, text)
        lookup = @files.get(docid)[:anchors_lookup] or return nil
        ["#{ncn_docid}_#{text}", "#{text}_#{ncn_docid}"]
          .detect { |a| lookup[a] }
      end

      def update_anchors_prep(docid)
        [@files.get(docid)&.key?(:anchors_lookup), @files.url?(docid),
         Metanorma::Utils::to_ncname(docid)]
      end

      # if there is a crossref to another document, with no anchor, retrieve the
      # anchor given the locality, and insert it into the crossref
      def update_anchor_create_loc(_bib, eref, docid)
        ins = eref.at(ns("./localityStack")) or return
        type = ins.at(ns("./locality/@type"))&.text
        type = "clause" if type == "annex"
        ref = ins.at(ns("./locality/referenceFrom"))&.text
        a = @files.get(docid, :anchors).dig(type, ref) or return
        ins << "<locality type='anchor'><referenceFrom>#{a}" \
          "</referenceFrom></locality>"
      end
    end
  end
end
