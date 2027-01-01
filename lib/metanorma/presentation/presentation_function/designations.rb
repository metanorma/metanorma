module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
    def related(docxml)
      docxml.xpath(ns("//fmt-related/semx")).each { |f| related1(f) }
    end

    # Only render related if rendered and hyperlinked
    def related1(node)
      p, ref, orig = related1_prep(node)
      label = @i18n.relatedterms[orig["type"]].upcase
      err = node.at(ns("./errormsg"))
      ret = if p && ref
              if p.text == ref.text
                "<em>#{Common::to_xml(ref)}</em>"
              else
                "<em>#{to_xml(p)}</em> (#{Common::to_xml(ref)})"
              end
            elsif err
              # generator-emitted term-resolution failure reports
              # (metanorma-model-iso#144) render in boldface
              "<strong>#{to_xml(err.children)}</strong>"
            else "<strong>**RELATED TERM NOT FOUND**</strong>"
            end
      node.children = (l10n("<p><strong>#{label}:</strong> #{ret}</p>"))
    end

    def related1_prep(node)
      p = node.at(ns("./fmt-preferred"))&.children
      ref = node.at(ns("./xref | ./eref | ./termref"))
      orig = semx_orig(node)
      [p, ref, orig]
    end

    def related_designation1(desgn)
      out = desgn.parent.at(ns("./fmt-#{desgn.name}"))
      d1 = semx_fmt_dup(desgn)
      %w(preferred admitted deprecates).each do |w|
        d = d1.at(ns("./#{w}[last()]")) and d.after("<fmt-#{w}/>")
      end
      out << d1
    end

    def designation(docxml)
      docxml.xpath(ns("//related")).each { |p| related_designation1(p) }
      docxml.xpath(ns("//preferred | //admitted | //deprecates"))
        .each { |p| designation1(p) }
      docxml.xpath(ns("//fmt-preferred | //fmt-admitted | //fmt-deprecates"))
        .each { |t| merge_second_preferred(t) }
      docxml.xpath(ns("//fmt-deprecates")).each { |d| deprecates(d) }
      docxml.xpath(ns("//fmt-admitted")).each { |d| admits(d) }
    end

    def deprecates(elem)
      descendant_elements(elem, "semx").each do |t|
        t["element"] == "deprecates" or next
        t.previous = @i18n.l10n("#{@i18n.deprecated}: ")
      end
    end

    def admits(elem); end

    def merge_second_preferred(term)
      pref = nil
      out = term.xpath(ns("./semx")).each_with_index
        .with_object([]) do |(p, i), m|
        if (i.zero? && (pref = p)) || merge_preferred_eligible?(pref, p)
          m << p
        else p.wrap("<p></p>")
        end
      end
      pref&.replace(merge_second_preferred1(out, term))
    end

    def merge_second_preferred1(desgns, term)
      desgns[1..].each(&:remove)
      ret = l10n(desgns.map { |x| to_xml(x) }.join("; "))
      # Node#ancestors(selector) matches via XPath per ancestor; this runs
      # per term, so walk parents directly.
      in_fmt_related = false
      parent = term.parent
      while parent.is_a?(Moxml::Element)
        if parent.name == "fmt-related"
          in_fmt_related = true
          break
        end
        parent = parent.parent
      end
      in_fmt_related or ret = "<p>#{ret}</p>"
      ret
    end

    def merge_preferred_eligible?(first, second)
      orig_first, orig_second, firstex, secondex =
        merge_preferred_eligible_prep(first, second)
      orig_first["geographic-area"] == orig_second["geographic-area"] &&
        firstex["language"] == secondex["language"] &&
        !orig_first.at(ns("./pronunciation | ./grammar | ./graphical-symbol")) &&
        !orig_second.at(ns("./pronunciation | ./grammar | ./graphical-symbol")) &&
        orig_first.name == "preferred" && orig_second.name == "preferred" &&
        !abbreviated?(firstex) && !abbreviated?(secondex)
    end

    # An abbreviated designation (expression carrying abbreviation-type,
    # ISO 10241-1's abbreviation sense - e.g. "IT" for "standard
    # tolerance") renders on its own line under the term per the ISO/IEC
    # Directives, Part 2 term-entry layout; it never merges into the
    # term's line with the synonym separator.
    def abbreviated?(expression)
      expression.is_a?(Moxml::Element) &&
        !expression.at(ns("./abbreviation-type")).nil?
    end

    def merge_preferred_eligible_prep(first, second)
      orig_first = semx_orig(first)
      orig_second = semx_orig(second)
      firstex = orig_first.at(ns("./expression")) || {}
      secondex = orig_second.at(ns("./expression")) || {}
      [orig_first, orig_second, firstex, secondex]
    end

    def designation1(desgn)
      desgn.parent.name == "related" and return
      out = desgn.parent.at(ns("./fmt-#{desgn.name}"))
      d1 = semx_fmt_dup(desgn)
      s = d1.at(ns("./source"))
      modification_dup_align(desgn.at(ns("./source")), s)
      name = d1.at(ns("./expression/name | ./letter-symbol/name | " \
                         "./graphical-symbol")) or return
      designation_annotate(d1, name, desgn)
      # taken out first: adding d1 to this document copies it
      src = s && "<fmt-termsource>#{to_xml(s.remove)}</fmt-termsource>"
      out << d1
      src and out << src
    end

    def designation_annotate(desgn, name, orig)
      designation_expression(desgn, name, orig)
      designation_field(desgn, name, orig)
      designation_grammar(desgn, name)
      designation_localization(desgn, name, orig)
      designation_pronunciation(desgn, name)
      designation_bookmarks(desgn, name)
      desgn.children = name.children
    end

    def designation_expression(desgn, name, orig)
      if origname = orig.at(ns("./expression/name"))
        element = "expression/name"
      elsif origname = orig.at(ns("./letter-symbol/name"))
        element = "letter-symbol/name"
      elsif origname = orig.at(ns("./graphical-symbol"))
        element = "graphical-symbol"
      end
      name.children = <<~XML.strip
        <semx element='#{element}' source='#{origname['id'] || origname['original-id']}'>#{to_xml(name.children).strip}</semx>
      XML
      designation_expression_boldface(desgn, name)
    end

    def designation_expression_boldface(desgn, name)
      name.name == "name" && desgn["element"] == "preferred" and
        name.children = "<strong>#{to_xml(name.children)}</strong>"
    end

    def designation_field(_desgn, name, orig)
      f = orig.xpath(ns("./field-of-application | ./usage-info"))
        &.map { |u| to_xml(semx_fmt_dup(u)) }&.join(", ")
      f&.empty? and return nil
      name << "<span class='fmt-designation-field'>, &#x3c;#{f}&#x3e;</span>"
    end

    def designation_grammar(desgn, name)
      g = desgn.at(ns("./expression/grammar")) or return
      ret = g.xpath(ns("./gender | ./number")).each_with_object([]) do |x, m|
        m << @i18n.grammar_abbrevs[x.text]
      end
      %w(isPreposition isParticiple isAdjective isVerb isAdverb isNoun)
        .each do |x|
        g.at(ns("./#{x}[text() = 'true']")) and ret << @i18n.grammar_abbrevs[x]
      end
      name << ", #{ret.join(', ')}"
    end

    def designation_localization(desgn, name, orig_desgn)
      loc = [desgn.at(ns("./expression/@language"))&.text,
             desgn.at(ns("./expression/@script"))&.text,
             orig_desgn.at("./@geographic-area")&.text].compact
      loc.empty? and return
      name << ", #{loc.join(' ')}"
    end

    def designation_pronunciation(desgn, name)
      f = desgn.at(ns("./expression/pronunciation")) or return
      name << ", /#{to_xml(f.children)}/"
    end

    def designation_bookmarks(desgn, name)
      descendant_elements(desgn, "bookmark").each { |b| name << b.remove }
    end
  end
end
end
