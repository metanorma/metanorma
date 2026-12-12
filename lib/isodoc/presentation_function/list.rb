module IsoDoc
  class PresentationXMLConvert < ::IsoDoc::Convert
    def dl(docxml)
      docxml.xpath(ns("//dl")).each { |f| dl1(f) }
    end

    def dl1(elem)
      elem.at(ns("./name")) and
        prefix_name(elem, {}, "", "name") # copy name to fmt-name
    end

    def ul(docxml)
      docxml.xpath(ns("//ul")).each { |f| ul1(f) }
      docxml.xpath(ns("//ul/li")).each { |f| ul_label(f) }
    end

    def ul1(elem)
      elem.at(ns("./name")) and
        prefix_name(elem, {}, "", "name") # copy name to fmt-name
    end

    def ol(docxml)
      ol_prep(docxml)
      docxml.xpath(ns("//ol")).each { |f| ol1(f) }
      docxml.xpath(ns("//ol/li")).each { |f| ol_label(f) }
    end

    def ol_numbering(docxml)
      docxml.xpath(ns("//ol")).each do |elem|
        elem["type"] ||= ol_depth(elem).to_s # feeds ol_label_format
      end
    end

    def ol_prep(docxml)
      ol_numbering(docxml)
      @xrefs.list_anchor_names(docxml.xpath(ns(@xrefs.sections_xpath)))
      @xrefs.localise_anchors("list")
      @xrefs.localise_anchors("listitem")
    end

    def ol_depth(node)
      depth = node.ancestors("ul, ol").size + 1
      @counter.ol_type(node, depth) # defined in Xref::Counter
    end

    def ol1(elem)
      elem["type"] ||= ol_depth(elem).to_s # feeds ol_label_format
      elem.at(ns("./name")) and
        prefix_name(elem, {}, "", "name") # copy name to fmt-name
    end

    def ol_label(elem)
      val = @xrefs.anchor(elem["id"] || elem["original-id"], :label, false)
      semx = "<semx element='autonum' source='#{elem['id'] || elem["original-id"]}'>#{val}</semx>"
      lbl = "<fmt-name>#{ol_label_format(semx, elem)}</fmt-name>"
      elem.add_first_child(lbl)
    end

    def ol_label_template(_elem)
      {
        boxed: %{<span class="fmt-label-boxed">%</span>},
        alphabet: %{%<span class="fmt-label-delim">)</span>},
        alphabet_upper: %{%<span class="fmt-label-delim">.</span>},
        roman: %{%<span class="fmt-label-delim">)</span>},
        roman_upper: %{%<span class="fmt-label-delim">.</span>},
        arabic: %{%<span class="fmt-label-delim">)</span>},
      }
    end

    def ol_label_format(semx, elem)
      template = ol_label_template(elem)[elem.parent["type"].to_sym]
      # types outside the template set are not decorated, e.g. xml2rfc v2
      # format strings passed through as ol/@type by metanorma-ietf
      template or return semx
      template.sub("%", semx)
    end

    def ul_label_list(_elem)
      %w(&#x2014;)
    end

    # Presentation metadata is fixed for the duration of conversion, but
    # this runs per list item: the whole-document XPath per <ul> is
    # quadratic on large documents. Memoize per converter instance.
    def ul_label_list_from_metadata(docxml)
      if instance_variable_defined?(:@ul_label_list_from_metadata)
        return @ul_label_list_from_metadata
      end

      list = docxml.xpath(ns("//presentation-metadata/ul-label-list"))
      @ul_label_list_from_metadata = list.empty? ? nil : list.map(&:text)
    end

    def ul_label(elem)
      val = ul_label_value(elem)
      semx = "<semx element='autonum' source='#{elem['id'] || elem["original-id"]}'>#{val}</semx>"
      lbl = "<fmt-name>#{semx}</fmt-name>"
      elem.add_first_child(lbl)
    end

    def ul_label_value(elem)
      depth = list_nesting_depth(elem)
      val = ul_label_list_from_metadata(elem.document.root) ||
        ul_label_list(elem)
      val[(depth - 1) % val.size]
    end

    # Walk parents directly: Node#ancestors(selector) runs an XPath match
    # per ancestor, which is quadratic on deeply nested lists.
    def list_nesting_depth(elem)
      depth = 0
      node = elem.parent
      while node.is_a?(Nokogiri::XML::Element)
        depth += 1 if node.name == "ul" || node.name == "ol"
        node = node.parent
      end
      depth
    end
  end
end
