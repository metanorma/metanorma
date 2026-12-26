module Metanorma
  module Standoc
    module Section
      def in_biblio?
        @biblio
      end

      def in_norm_ref?
        @norm_ref
      end

      def bibliography_parse(attrs, xml, node)
        x = biblio_prep(attrs, xml, node) and return x
        @biblio = true
        attrs = attrs.merge(normative: node.attr("normative") || false)
        xml.references **attr_code(attrs) do |xml_section|
          section_title(xml_section, node.title)
          xml_section << node.content
        end
        @biblio = false
      end

      def bibitem_parse(attrs, xml, node)
        norm_ref = @norm_ref
        biblio = @biblio
        @biblio = false
        @norm_ref = false
        ret = clause_parse(attrs, xml, node)
        @biblio = biblio
        @norm_ref = norm_ref
        ret
      end

      def norm_ref_parse(attrs, xml, node)
        x = biblio_prep(attrs, xml, node) and return x
        @norm_ref = true
        attrs = attrs.merge(normative: node.attr("normative") || true)
        xml.references **attr_code(attrs) do |xml_section|
          section_title(xml_section, node.title)
          xml_section << node.content
        end
        @norm_ref = false
      end

      def biblio_prep(attrs, xml, node)
        if node.option? "bibitem"
          bibitem_parse(attrs, xml, node)
        else
          node.attr("style") == "bibliography" or
            @log.add("STANDOC_16", node)
          nil
        end
      end

      def emend_biblio(xml, code, opts)
        emend_biblio_id(xml, code)
        emend_biblio_title(xml, code, opts[:title])
        emend_biblio_usrlbl(xml, opts[:usrlbl])
        emend_biblio_fn(xml, opts[:fn])
        emend_biblio_display_tag(xml, opts)
      end

      # ReducedBibliographicItem content order in biblio.rng: bibitems are
      # appended by Relaton in relaton's order, so emendations must insert
      # at the schema position or the document fails RNG validation.
      BIBITEM_CHILD_ORDER = %w[
        fetched formattedref title uri docidentifier docnumber date contributor
        edition version note language locale script abstract status copyright
        relation series medium place price extent size accesslocation license
        classification keyword validity depiction
      ].freeze

      def emend_biblio_insert(xml, name, markup)
        order = BIBITEM_CHILD_ORDER.index(name) or
          return xml.root << markup
        anchor = successor = nil
        xml.root.element_children.each do |c|
          idx = BIBITEM_CHILD_ORDER.index(c.name) or next
          idx <= order ? anchor = c : successor ||= c
        end
        if anchor then anchor.next = markup
        elsif successor then successor.add_previous_sibling(markup)
        else xml.root << markup
        end
      end

      # `:biblio-tag-display: true` makes the author-supplied reference
      # label (the reftext in `* [[[ID,Display text]]]`, or the `(label)`
      # of the `(label)code` form) the biblio-tag of a resolved reference
      # too: resolved and manual entries then share one labelling scheme
      # instead of resolved entries taking Relaton's authoritative
      # identifier. A label that merely repeats the anchor (no display
      # text was given) is ignored.
      def emend_biblio_display_tag(xml, opts)
        display = biblio_display_tag(opts) or return
        emend_biblio_insert(xml, "docidentifier",
                            "<docidentifier scope='biblio-tag' " \
                            "type='biblio-tag-display'>#{display}</docidentifier>")
      end

      def emend_biblio_id(xml, code)
        unless xml.at("/bibitem/docidentifier[not(@type = 'DOI')][text()]") ||
            /^doi:/.match?(code)
          @log.add("STANDOC_17", nil, params: [code])
          emend_biblio_insert(xml, "docidentifier",
                              "<docidentifier>#{code}</docidentifier>")
        end
      end

      # supply title if missing;
      # add title with spans in it as formattedref, to emend bibitem with later
      def emend_biblio_title(xml, code, title)
        fmt = /<span class=|<fn/.match?(title)
        unless xml.at("/bibitem/title[text()]")
          @log.add("STANDOC_18", nil, params: [code])
          !fmt and
            emend_biblio_insert(
              xml, "title", "<title>#{title || '(MISSING TITLE)'}</title>"
            )
        end
        fmt and emend_biblio_insert(xml, "formattedref",
                                    "<formattedref>#{title}</formattedref>")
      end

      def emend_biblio_usrlbl(xml, usrlbl)
        usrlbl or return
        emend_biblio_insert(
          xml, "docidentifier",
          "<docidentifier type='metanorma'>#{mn_code(usrlbl)}</docidentifier>"
        )
      end

      def emend_biblio_fn(xml, fnote)
        fnote or return
        emend_biblio_insert(
          xml, "note",
          "<note type='Unpublished-Status'><p>#{fnote}</p></note>"
        )
      end
    end
  end
end
