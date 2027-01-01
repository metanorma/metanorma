module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    def docid_prefixes(docxml)
      docxml.xpath(ns("//references/bibitem/docidentifier")).each do |i|
        i.children = docid_prefix(i["type"], to_xml(i.children))
      end
    end

    def pref_ref_code(bib)
      bib["suppress_identifier"] == "true" and return nil
      ret = bib.xpath(ns("./docidentifier[@scope = 'biblio-tag']"))
      ret.empty? or return ret.map { |x| to_xml(x.children) }
      ret = pref_ref_code_markup(bib) || pref_ref_code_parse(bib) or return nil
      ins = bib.at(ns("./docidentifier[last()]"))
      ret.reverse_each do |r|
        id = docid_l10n(r, citation: false)
        ins.next = "<docidentifier scope='biblio-tag'>#{id}</docidentifier>"
      end
      ret
    end

    # Markup-preserving identifier: when the source docidentifier itself
    # carries inline structure (semx, sup, sub...), keep that markup for
    # the biblio-tag instead of the renderer's flat text, which would
    # drop presentation structure like the sup in "ISO 712<sup>1</sup>".
    def pref_ref_code_markup(bib)
      ids = bib.xpath(ns("./docidentifier[not(@scope)]"))
        .reject { |x| %w(metanorma metanorma-ordinal).include?(x["type"]) }
        .select { |x| x.elements.any? }
      ids.empty? and return nil
      [to_xml(ids.first.children)]
    end

    def pref_ref_code_parse(bib)
      data, = @bibrender.parse(bib)
      ret = data[:authoritative_identifier] or return nil
      ret.empty? and return nil
      ret.map { |x| @i18n.l10n(x) } # get rid of `<esc>` wrappers
    end

    # returns [metanorma, non-metanorma, DOI/ISSN/ISBN] identifiers
    def bibitem_ref_code(bib)
      ret = bibitem_ref_code_prep(bib)
      ret.all?(&:nil?) or return ret
      bib["suppress_identifier"] == "true" and return [nil, nil, nil, nil, nil]
      # [nil, no_identifier(bib), nil, nil]
      [nil, nil, nil, nil, nil]
    end

    def bibitem_ref_code_prep(bib)
      id = bib.at(ns("./docidentifier[@type = 'metanorma']"))
      id1 = pref_ref_code(bib)
      id2 = bib.at(ns("./docidentifier[#{SERIAL_NUM_DOCID}]"))
      id3 = bib.at(ns("./docidentifier[@type = 'metanorma-ordinal']"))
      id4 = bib.at(ns("./docidentifier[@type = 'title']")) ||
        bib.at(ns("./docidentifier[@type = 'author-date']"))
      [id, id1, id2, id3, id4]
    end

    def no_identifier(bib)
      @i18n.no_identifier or return nil
      id = bib.document.create_element("docidentifier")
      id << @i18n.no_identifier
      id
    end

    def xml_to_string_skip_fn(node)
      # Serialize in a throwaway fragment rather than a copy inside the
      # document: the copy advances the document's mutation clock and
      # makes the descendant XPath rebuild the native element index.
      fragment = Moxml::DocumentFragment.parse(to_xml(node.children))
      fragment.xpath(".//fn").each(&:remove)
      to_xml(fragment.children)
    end

    def bracket_if_num(num)
      num.nil? and return nil
      num = xml_to_string_skip_fn(num).sub(/^\[/, "").sub(/\]$/, "")
      /^\d+$/.match?(num) and return "[#{num}]"
      num
    end

    def bracket(num)
      num.nil? and return nil
      num = xml_to_string_skip_fn(num).sub(/^\[/, "").sub(/\]$/, "")
      "[#{num}]"
    end

    def unbracket1(ident)
      ident.nil? and return nil
      ident.is_a?(String) or ident = xml_to_string_skip_fn(ident)
      ident.sub(/^\[/, "").sub(/\]$/, "")
    end

    def unbracket(ident)
      if ident.respond_to?(:size)
        ident.map { |x| unbracket1(x) }.join("&#xA0;/ ")
      else unbracket1(ident)
      end
    end

    def render_identifier(ident)
      metanorma = bracket(ident[0])
      sdo = unbracket(ident[1])
      # A display identifier that is the bracketed label itself (the
      # author's display label, biblio-tag-display): the label is the
      # whole biblio-tag, so the identifier is not repeated after it
      sdo = nil if display_tag?(ident[1], metanorma)
      { metanorma: metanorma, sdo: sdo, doi: unbracket(ident[2]),
        ordinal: bracket(ident[3]), content: unbracket(ident[4]) }
    end

    def display_tag?(idents, metanorma)
      metanorma && idents.is_a?(Array) &&
        idents.map { |x| x.to_s.strip } == [metanorma.to_s.strip]
    end
  end
end
end
