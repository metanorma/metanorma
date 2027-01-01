module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    def references_render(docxml)
      items = docxml.xpath(ns("//references/bibitem"))
      refs = items.each_with_object([]) do |b, m|
        m << to_xml(reference_render_copy(b))
      end.join
      @bibrender.render_all("<references>#{refs}</references>")
    end

    # The renderer takes namespace-free XML, and preparing a bibitem for it
    # edits the node: each bibitem is copied on its own — never the whole
    # document, which on large documents doubled the tree for the sake of
    # its references — and the namespaces are stripped on that copy.
    def reference_render_copy(bib)
      copy = Moxml.parse(to_xml(bib))
      copy.remove_namespaces!
      root = copy.root
      prep_for_rendering(root)
      root
    end

    def prep_for_rendering(bib)
      bib["suppress_identifier"] == true and
        bib.xpath(ns("./docidentifier")).each(&:remove)
      bib["type"] ||= "standard"
      # The renderer takes flat identifier text; inline markup (semx, sup)
      # in the source docidentifier yields an empty composition.
      bib.xpath("./docidentifier").each do |d|
        d.elements.any? and d.children = d.text
      end
    end

    def bibitem(bib, renderings)
      implicit_reference(bib) and bib["hidden"] = "true"
      notes_inside_bibitem(bib)
      bibrender_item(bib, renderings)
      add_id_to_display_bib_notes(bib)
      @xrefs.bibitem_note_names(bib)
    end

    def notes_inside_bibitem(bib)
      while (n = bib.next_element) && n.name == "note"
        n["type"] = (n["type"] ? "display,#{n['type']}" : "display")
        bib << n.remove
      end
    end

    def add_id_to_display_bib_notes(bib)
      bib.xpath(ns("./note")).each do |n|
        t = n["type"] or next
        t.split(",").map(&:strip).include?("display") or next
        add_id(n)
      end
    end

    def bibrender_item(bib, renderings)
      if (f = bib.at(ns("./formattedref"))) && bib.at(ns("./title")).nil?
        bibrender_formattedref(f, bib)
      else bibrender_relaton(bib, renderings)
      end
      strip_retained_semantic_ids(bib)
      bibitem_notes(bib)
    end

    def bibrender_formattedref(formattedref, bib); end

    def bibrender_relaton(bib, renderings)
      r = renderings[bib["id"]] or return
      f = r[:formattedref] or return
      f &&= "<formattedref>#{f}</formattedref>"
      if x = bib.at(ns("./formattedref"))
        x.replace(f)
      elsif bib.children.empty?
        bib << f
      else
        bib.children.first.previous = f
      end
    end

    # When a bibitem is rendered through relaton, the rendered formattedref
    # supersedes the retained raw title. The title subtree's renderable ids
    # are transferred to original-id, mirroring the semx convention on
    # in-place elements: the FO tree must see each id only once, since FOP
    # treats a duplicate id as fatal.
    def strip_retained_semantic_ids(bib)
      title = bib.at(ns("./title")) or return
      bib.at(ns("./formattedref")) or return
      title.xpath("self::*[@id] | .//*[@id]").each do |x|
        next unless x["id"]
        x["original-id"] = x["id"]
        x.delete("id")
      end
    end

    def bibitem_notes(bib)
      f = bib.at(ns("./formattedref")) or return
      bibnote_extract(bib, "display").each do |n|
        f << bibitem_display_note(n)
        transfer_id(n, f.elements.last)
      end
    end

    def bibitem_display_note(note)
      body = to_xml(semx_fmt_dup(note))
      extra = note["type"].to_s.split(",").map(&:strip) - ["display"]
      extra.reject!(&:empty?)
      return "<note type='display'>#{body}</note>" if extra.empty?

      type = extra.first.gsub("&", "&amp;").gsub("'", "&apos;")
      "<admonition type='#{type}'>#{body}</admonition>"
    end

    def authored_display_tag(bib)
      display = @authored_display_tags&.[](bib["id"])
      display unless display.nil? || display.empty?
    end

    def bibliography_bibitem_number_skip(bibitem)
      implicit_reference(bibitem) ||
        authored_display_tag(bibitem) ||
        bibitem.at(ns(".//docidentifier[@type = 'metanorma']")) ||
        bibitem.at(ns(".//docidentifier[@type = 'metanorma-ordinal']")) ||
        bibitem["suppress_identifier"] == "true" ||
        bibitem["hidden"] == "true" || bibitem.parent["hidden"] == "true"
    end

    def bibliography_bibitem_number(docxml)
      i = 0
      docxml.xpath(ns("//references")).each do |r|
        r.xpath(ns("./bibitem")).each do |b|
          i = bibliography_bibitem_number1(b, i, r["normative"] == "true")
        end
      end
      reference_names docxml
      bibliography_bibitem_tag(docxml)
    end

    def bibliography_bibitem_number1(bibitem, idx, normative)
      ins = bibliography_bibitem_number_insert_pt(bibitem)
      mn = bibitem.at(ns(".//docidentifier[@type = 'metanorma']")) and
        /^\[?\d+\]?$/.match?(mn.text) and mn.remove # ignore numbers already inserted
      if !bibliography_bibitem_number_skip(bibitem) && (!normative || mn)
        # respect numeric ids in normative only if already inserted
        idx += 1
        ins.next =
          "<docidentifier type='metanorma-ordinal'>[#{idx}]</docidentifier>"
      end
      idx
    end

    def bibliography_bibitem_number_insert_pt(bibitem)
      bibitem.children.empty? and bibitem.add_child(" ")
      unless d = bibitem.at(ns(".//docidentifier"))
        d = bibitem.children.first
        d.previous = " " and return d.previous
      end
      unless ins = d.previous_element
        d.previous = " "
        ins = d.previous
      end
      ins
    end

    def bibliography_bibitem_tag(docxml)
      [true, false].each do |norm|
        i = 0
        docxml.xpath(ns("//references[@normative = '#{norm}']")).each do |r|
          i = bibliography_bibitem_tag1(r, i, norm)
        end
      end
    end

    def bibliography_bibitem_tag1(ref, idx, norm)
      ref.xpath(ns("./bibitem")).each do |b|
        implicit_reference(b) and next
        b["suppress_identifier"] == "true" and next
        idx += 1 unless b["hidden"]
        insert_biblio_tag(b, idx, !norm, standard?(b))
      end
      idx
    end

    def insert_biblio_tag(bib, ordinal, biblio, standard)
      datefn = date_note_process(bib)
      ids = bibitem_ref_code(bib)
      idents = render_identifier(ids)
      ret = if biblio then biblio_ref_entry_code(ordinal, idents,
                                                 standard, datefn, bib)
            else norm_ref_entry_code(ordinal, idents, standard, datefn, bib)
            end
      bib.add_first_child("<biblio-tag>#{@i18n.l10n(ret)}</biblio-tag>")
    end

    def norm_ref_entry_code(_ordinal, ids, _standard, datefn, _bib)
      ret = esc((ids[:ordinal] || ids[:content] || ids[:metanorma] || ids[:sdo])
        .to_s)
      (ids[:ordinal] || ids[:metanorma]) && ids[:sdo] and
        ret += ", #{esc ids[:sdo]}"
      ret += datefn
      ret.empty? and return ret
      ids[:sdo] and ret += ","
      ret.sub(",", "").strip.empty? and return ""
      "#{ret} "
    end

    # if ids is just a number, only use that ([1] Non-Standard)
    # else, use both ordinal, as prefix, and ids
    # The footnote (datefn) always lands between the bracketed ordinal and
    # the <tab/>, regardless of whether the docidentifier is present, so
    # placement stays consistent across bibitems.
    def biblio_ref_entry_code(ordinal, ids, _standard, datefn, bib)
      if (display = authored_display_tag(bib))
        return prefix_bracketed_ref("#{esc(display)}#{datefn}")
      end
      ret = esc(ids[:ordinal]) || esc(ids[:content]) || esc(ids[:metanorma]) ||
        "[#{esc ordinal.to_s}]"
      ret = prefix_bracketed_ref("#{ret}#{datefn}")
      if ids[:sdo] && !ids[:sdo].empty?
        ret += "#{esc ids[:sdo]}, "
      end
      ret
    end

    def prefix_bracketed_ref(text)
      "#{text}<tab/>"
    end

    def bibnote_extract(bib, type)
      bib.xpath(ns("./note")).each_with_object([]) do |n, m|
        n["type"] or next
        n["type"].split(",").map(&:strip).include?(type) and m << n
      end
    end

    # Strip any fns in docidentifier before they are extracted for rendering.
    # `nostatus(...)` on the reference suppresses its status footnote
    # ("Withdrawn.", "Cancelled and replaced by ...", "Under preparation.").
    def date_note_process(bib)
      ret = ident_fn(bib)
      date_note = bibnote_extract(bib, "Unpublished-Status")
      date_note.empty? and return ret
      if bib["suppress_status_note"] == "true"
        date_note.each(&:remove)
        return ret
      end
      id = minted_id(date_note.first.content)
      <<~XML
        #{ret}<fn id='#{id}' reference='#{id}'><p>#{date_note.first.content}</p></fn>
      XML
    end

    def ident_fn(bib)
      bib.elements.each do |d|
        next unless d.name == "docidentifier"

        fn = first_descendant_element(d, "fn") or next
        return to_xml(fn.remove)
      end
      ""
    end

    # reference not to be rendered because it is deemed implicit
    # in the standards environment
    def implicit_reference(bib)
      bib["hidden"] == "true"
    end

    # DOI, ISSN, ISBN cover term
    SERIAL_NUM_DOCID = <<~XPATH.strip.freeze
      @type = 'DOI' or @type = 'doi' or @type = 'ISSN' or @type = 'issn' or @type = 'ISBN' or @type = 'isbn' or starts-with(@type, 'ISSN.') or starts-with(@type, 'ISBN.') or starts-with(@type, 'issn.') or starts-with(@type, 'isbn.')
    XPATH

    SERIAL_DOCID_TYPES = %w[DOI doi ISSN issn ISBN isbn metanorma].freeze

    def standard?(bib)
      ret = false
      bib.xpath(ns("./docidentifier")).each do |id|
        type = id["type"]
        type.nil? and next
        SERIAL_DOCID_TYPES.include?(type) and next
        type.start_with?("ISSN.", "ISBN.", "issn.", "isbn.") and next
        ret = true
      end
      ret
    end
  end
end
end
