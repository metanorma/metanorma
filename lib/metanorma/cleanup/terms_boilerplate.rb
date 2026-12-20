module Metanorma
  module Standoc
    module Boilerplate
      def external_terms_boilerplate(sources)
        e = @i18n.external_terms_boilerplate
        e.gsub(/%(?=\p{P}|\p{Z}|$)/, sources || "???")
      end

      def internal_external_terms_boilerplate(sources)
        e = @i18n.internal_external_terms_boilerplate
        e.gsub(/%(?=\p{P}|\p{Z}|$)/, sources || "??")
      end

      def term_defs_boilerplate(div, source, term, _preface, isodoc)
        verify_term_defs_source(source)
        a = @i18n.term_def_boilerplate and
          term_def_boilerplate_insert(div,
                                      boilerplate_snippet_convert(a, isodoc))
        a = if source.empty? && term.nil? then @i18n.no_terms_boilerplate
            else term_defs_boilerplate_cont(source, term, isodoc)
            end
        a and div.next = boilerplate_snippet_convert(a, isodoc)
      end

      # A taste whose i18n sets term_def_boilerplate_numbered (IALA) gets the
      # term_def_boilerplate as its own untitled terms subclause, numbered
      # with the terms that follow it; everyone else gets loose content.
      # An empty boilerplate gets no subclause, so it takes no number.
      # The subclause goes after all the section's loose blocks, just before
      # its first term, terms or definitions: standoc.rng allows no block
      # after a subclause, and the author's intro stays above it.
      def term_def_boilerplate_insert(div, content)
        if !@i18n.get["term_def_boilerplate_numbered"] ||
            content.strip.empty?
          return div.next = content
        end

        sub = "<terms #{add_id_text}>#{content}</terms>"
        sect = term_def_boilerplate_section(div)
        if (first = sect.at("./term | ./terms | ./definitions"))
          first.previous = sub
        else sect.add_child(sub)
        end
      end

      # div is the section title, or the placeholder text inside a
      # "(default)" boilerplate clause or note of that section.
      def term_def_boilerplate_section(div)
        sect = div.parent
        sect["type"] == "boilerplate" &&
          %w(clause note).include?(sect.name) and sect = sect.parent
        sect
      end

      def verify_term_defs_source(source)
        source.each do |s|
          @anchors[s["bibitemid"]] or
            @log.add("STANDOC_28", nil, params: [s["bibitemid"]])
        end
      end

      def term_defs_boilerplate_cont(src, term, isodoc)
        sources = isodoc.sentence_join(src.map do |s|
          %{&lt;&lt;#{s['bibitemid']}&gt;&gt;}
        end).gsub("&lt;", "<").gsub("&gt;", ">")
        if src.empty? then @i18n.internal_terms_boilerplate
        elsif term.nil? then external_terms_boilerplate(sources)
        else
          internal_external_terms_boilerplate(sources)
        end
      end

      def termdef_boilerplate_cleanup(xmldoc)
        # termdef_remove_initial_paras(xmldoc)
      end

      def termdef_remove_initial_paras(xmldoc)
        xmldoc.xpath("//terms/p | //terms/ul").each(&:remove)
      end

      def termdef_boilerplate_insert(xmldoc, isodoc, once = false)
        if once
          f = termdef_boilerplate_insert_location(xmldoc) and
            termdef_boilerplate_insert1(f, xmldoc, isodoc)
        else
          xmldoc.xpath(self.class::TERM_CLAUSE).each do |f|
            termdef_boilerplate_insert1(f, xmldoc, isodoc)
          end
        end
      end

      def termdef_boilerplate_insert_location(xmldoc)
        f = xmldoc.at(self.class::TERM_CLAUSE)
        root = xmldoc.at("//sections/terms | //sections/clause[@type = 'terms']")
        if f && root && f["id"] != root["id"]
          f = termdef_boilerplate_climb_up(f, root)
        elsif !f && root then f = root
        end
        f
      end

      def termdef_boilerplate_climb_up(clause, container)
        container.at(".//*[@id = '#{clause['id']}']") or return clause
        while (n = clause.parent)
          n.at(".//definitions") and break
          clause = n
          n["id"] == container["id"] and break
        end
        clause
      end

      def termdef_boilerplate_insert1(sect, xmldoc, isodoc)
        ins = sect.at("./title")
        if (ins2 = sect.at("./clause[@type = 'boilerplate'] | " \
                "./note[@type = 'boilerplate']"))
          ins2.text.strip.downcase == "(default)" or return
          ins2.children = " "
          ins = ins2.children.first
        end
        term_defs_boilerplate(ins, xmldoc.xpath(".//termdocsource"),
                              sect.at(".//term"), sect.at(".//p"), isodoc)
      end
    end
  end
end
