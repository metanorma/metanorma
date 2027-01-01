module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    DESIGNATION_ELEMS =
      %w(preferred admitted deprecates related definition source).freeze

    # Union XPaths: one evaluation per term replaces the original six
    # nested xpath/at pairs (O(terms × designation-elems) XPathContext
    # setups). The removal set (fmt-name/fmt-xref-label under designation
    # elements) and the removal targets (empty fmt-* containers) are
    # disjoint node sets, so evaluating removal after collection preserves
    # the original interleaved order's outcome.
    TERMCLEANUP_REMOVE_XPATH =
      DESIGNATION_ELEMS.flat_map do |w|
        %w(fmt-name fmt-xref-label).map { |n| "./#{w}//#{n}" }
      end.join(" | ").freeze

    TERMCLEANUP_TARGET_XPATH =
      DESIGNATION_ELEMS.map do |w|
        n = w == "source" ? "fmt-termsource" : "fmt-#{w}"
        ".//#{n}"
      end.join(" | ").freeze

    def target_desgn_elem(name)
      target = "fmt-#{name}"
      name == "source" and target = "fmt-termsource"
      target
    end

    def termcontainers(docxml)
      docxml.xpath(ns("//term")).each do |t|
        DESIGNATION_ELEMS.each do |w|
          target = target_desgn_elem(w)
          d = t.at(ns("./#{w}[last()]")) and d.after("<#{target}/>")
        end
      end
    end

    def termcleanup(docxml)
      docxml.xpath(ns("//term")).each do |t|
        t.xpath(ns(TERMCLEANUP_REMOVE_XPATH)).each(&:remove)
        t.xpath(ns(TERMCLEANUP_TARGET_XPATH)).each do |f|
          f.children.empty? and f.remove
        end
      end
    end

    def termexample(docxml)
      docxml.xpath(ns("//termexample")).each { |f| example1(f) }
    end

    def termnote(docxml)
      docxml.xpath(ns("//termnote")).each { |f| termnote1(f) }
    end

    def termnote_delim(_elem, lbl)
      l10n(i18n_delim("termnote", ": "), { prev: lbl })
    end

    def termnote1(elem)
      lbl = termnote_label(elem)
      prefix_name(elem, { label: termnote_delim(elem, lbl) },
                  lower2cap(lbl), "name")
    end

    def termnote_label(elem)
      @xrefs.anchor(elem["id"], :label, false) || "???"
    end

    def termdefinition(docxml)
      docxml.xpath(ns("//term[definition]")).each { |f| termdefinition1(f) }
    end

    def termdefinition1(elem)
      d = elem.xpath(ns("./definition"))
      d1 = elem.at(ns("./fmt-definition"))
      if d.size > 1 then multidef(elem, d, d1)
      else singledef(elem, d, d1)
      end
      unwrap_definition(elem, d1)
      s1 = d.flat_map { |definition| descendant_elements(definition, "source") }
      s2 = descendant_elements(d1, "source")
      s1.each_with_index do |s, i|
        modification_dup_align(s, s2[i])
      end
      termdomain(elem, d1)
    end

    def multidef(_elem, defn, fmt_defn)
      ret = defn.each_with_object([]) do |f, m|
        c = to_xml(semx_fmt_dup(f))
        m << "<li #{add_id_text(c)}>#{c}</li>"
      end
      fmt_defn << "<ol #{add_id_text(ret.join("\n"))}>#{ret.join("\n")}</ol>"
    end

    def singledef(_elem, defn, fmt_defn)
      fmt_defn << semx_fmt_dup(defn.first)
    end

    def unwrap_definition(_elem, fmt_defn)
      descendant_elements(fmt_defn, "semx").each do |d|
        d["element"] == "definition" or next
        %w(verbal-definition non-verbal-representation).each do |e|
          v = d.elements.find { |c| c.name == e }
          v&.replace(v.children)
        end
      end
    end

    def termdomain(elem, fmt_defn)
      d = first_descendant_element(elem, "domain") or return
      p = first_descendant_element(fmt_defn, "p") or return
      d1 = semx_fmt_dup(d)
      p.add_first_child "&lt;#{to_xml(d1)}&gt;  "
    end

    # TODO should I wrap fmt-definition//termsource in fmt-termsource,
    # in order to preserve termsource attributes?
    # differentiating term and nonterm source under designations is not worth it
    def termsource(docxml)
      copy_baselevel_termsource(docxml)
      docxml.xpath(ns("//fmt-termsource/source | //fmt-definition//source | //fmt-preferred//source | //fmt-admitted//source | //fmt-deprecates//source"))
        .each do |f|
        termsource_modification(f)
      end
      docxml.xpath(ns("//fmt-preferred//fmt-termsource | //fmt-admitted//fmt-termsource | //fmt-deprecates//fmt-termsource"))
        .each do |f|
          termsource_designation(f)
        end
      docxml.xpath(ns("//fmt-termsource/source | //fmt-definition//source | //fmt-preferred//source | //fmt-admitted//source | //fmt-deprecates//source"))
        .each do |f|
        f.parent and termsource1(f)
      end
    end

    def termsource_designation(fmtsource)
      p = fmtsource.previous_element
      p&.name == "p" or return
      p << " "
      p << fmtsource.children
    end

    def copy_baselevel_termsource(docxml)
      docxml.xpath(ns("//term[source]")).each do |x|
        s = x.xpath(ns("./source"))
        s1 = x.at(ns("./fmt-termsource"))
        s.each do |ss|
          dup = ss.clone
          modification_dup_align(ss, dup)
          s1 << dup
        end
        strip_duplicate_ids(nil, s, s1)
        %w(status type).each { |a| s[0][a] and s1[a] = s[0][a] }
      end
    end

    def modification_dup_align(sem, pres)
      m = sem&.at(ns("./modification")) or return
      m1 = pres.at(ns("./modification"))
      if m["original-id"]
        m["id"] = m["original-id"]
        m.delete("original-id")
      end
      new_m1 = semx_fmt_dup(m)
      m1.replace("<modification>#{to_xml(new_m1)}</modification>")
    end

    def esc_origin(element)
      element.xpath(ns(".//origin")).each do |origin|
        origin.wrap("<esc></esc>")
      end
    end

    # concatenate sources. localise the concatenation, escaping the docids
    # within the concatenands
    # from punctuation localisation: l10n(<esc>A</esc>, <esc>B</esc>)
    # pass the result to termsource_label, where it will be appended after
    # "SOURCE: ", and therefore again needs to be escaped
    def termsource1(elem)
      ret = [semx_fmt_dup(elem)]
      while elem.next_element&.name == "source"
        ret << semx_fmt_dup(elem.next_element.remove)
      end
      ret.each { |element| esc_origin(element) }
      s = ret.map { |x| to_xml(x) }.map(&:strip)
        .join(termsource_join_delim(elem))
      termsource_label(elem, @i18n.l10n(s))
    end

    def termsource_join_delim(_elem)
      "; "
    end

    def termsource_label(elem, sources)
      elem.replace(l10n("[#{@i18n.source}: #{esc sources}]"))
    end

    def termsource_modification(elem)
      elem.xpath(".//text()[normalize-space() = '']").each(&:remove)
      origin = elem.at(ns("./origin"))
      s = termsource_status(elem["status"]) and
        origin.next = l10n(", #{s}", @lang, @script, { prev: origin.text })
      mod = elem.at(ns("./modification")) or return
      termsource_add_modification_text(mod)
    end

    def termsource_mod_text_delim(_elem)
      " &#x2014; "
    end

    def termsource_add_modification_text(mod)
      mod or return
      if mod.text.strip.empty?
        mod.remove
        return
      end
      mod.previous = termsource_mod_text_delim(mod)
      c = mod.at(ns("./semx")) || mod
      c.elements.size == 1 and c.children = to_xml(c.elements[0].children)
      mod.replace(mod.children)
    end

    def termsource_status(status)
      case status
      when "modified" then @i18n.modified
      when "adapted" then @i18n.adapted
      end
    end

    def term(docxml)
      docxml.xpath(ns("//term")).each { |f| term1(f) }
    end

    def term1(elem)
      lbl = @xrefs.anchor(elem["id"], :label, false) or return
      prefix_name(elem, {}, "#{lbl}#{clausedelim}", "name")
    end
  end
end
end
