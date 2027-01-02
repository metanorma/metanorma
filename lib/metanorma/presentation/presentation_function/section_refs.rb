module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    def references(docxml)
      @authored_display_tags = authored_display_tags(docxml)
      @ref_renderings = references_render(docxml)
      prefetch_pubid_annotations(docxml)
      docxml.xpath(ns("//references/bibitem")).each do |x|
        bibitem(x, @ref_renderings)
        reference_name(x)
      end
      bibliography_bibitem_number(docxml)
      hidden_items(docxml)
      move_norm_ref_to_sections(docxml)
    end

    # Warm the pubid annotation memo for every reference identifier before
    # the per-bibitem walk: the walk asks the same registry of pubid
    # flavors for each identifier, and passing the identifiers in one
    # flavor-major batch loads each flavor's grammar once instead of once
    # per identifier. The computed memo entries are exactly what the
    # per-identifier lookup would have produced.
    def prefetch_pubid_annotations(docxml)
      sdos = docxml.xpath(ns("//references/bibitem")).filter_map do |bib|
        code = bibitem_ref_code(bib)
        code && code[1] ? unbracket(code[1]) : nil
      rescue StandardError
        nil
      end
      std_docid_semantic_prefetch(sdos)
    end

    def authored_display_tags(docxml)
      xpath = "//references/bibitem/docidentifier" \
              "[@scope = 'biblio-tag'][@type = 'biblio-tag-display']"
      docxml.xpath(ns(xpath)).each_with_object({}) do |d, m|
        m[d.parent["id"]] ||= to_xml(d.children)
      end
    end

    def reference_names(docxml)
      docxml.xpath(ns("//bibitem[not(ancestor::bibitem)]")).each do |ref|
        reference_name(ref)
      end
    end

    def reference_name(ref)
      identifiers = render_identifier(bibitem_ref_code(ref))
      reference = docid_l10n(identifiers[:content] || identifiers[:metanorma] ||
                             identifiers[:sdo] || identifiers[:ordinal] ||
                             identifiers[:doi])
      @xrefs.get[ref["id"]] = { xref: esc(reference), type: "bibitem" }
    end

    def move_norm_ref_to_sections(docxml)
      docxml.at(ns(@xrefs.klass.norm_ref_xpath)) or return
      s = move_norm_ref_to_sections_insert_pt(docxml) or return
      docxml.xpath(ns(@xrefs.klass.norm_ref_xpath)).each do |r|
        r.at("./ancestor::xmlns:bibliography") or next
        s << r.remove
      end
    end

    def move_norm_ref_to_sections_insert_pt(docxml)
      s = docxml.at(ns("//sections")) and return s
      s = docxml.at(ns("//preface")) and
        return s.after("<sections/>").next_element
      docxml.at(ns("//annex | //bibliography"))&.before("<sections/>")
        &.previous_element
    end

    def hidden_items(docxml)
      docxml.xpath(ns("//references[bibitem/@hidden = 'true']")).each do |x|
        x.at(ns("./bibitem[not(@hidden = 'true')]")) and next
        x.elements.map(&:name).any? do |n|
          !%w(title bibitem).include?(n)
        end and next
        x["hidden"] = "true"
      end
    end
  end
end
end
