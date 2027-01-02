module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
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
      depth = list_nesting_depth(node) + 1
      ol_label_list_value(node, depth) ||
        @counter.ol_type(node, depth) # defined in Xref::Counter
    end

    # Ordered-list numbering styles by nesting depth, when the author has
    # not named an ol/@type. A flavour declares its own sequence through
    # <presentation-metadata><ol-label-list> entries (which take precedence)
    # or by overriding ol_label_list. Entries are ol/@type values and
    # repeat cyclically through the nesting depths.
    def ol_label_list_value(elem, depth)
      list = ol_label_list_from_metadata(elem.document.root) ||
        ol_label_list(elem)
      list or return nil
      list[(depth - 1) % list.size].to_sym
    end

    def ol_label_list(_elem)
      nil
    end

    # Presentation metadata is fixed for the duration of conversion, but
    # this runs per list item: memoize per converter instance (see
    # ul_label_list_from_metadata).
    def ol_label_list_from_metadata(docxml)
      if instance_variable_defined?(:@ol_label_list_from_metadata)
        return @ol_label_list_from_metadata
      end

      list = docxml.xpath(ns("//presentation-metadata/ol-label-list"))
        .map { |x| x.text.strip }.reject(&:empty?)
      @ol_label_list_from_metadata = list.empty? ? nil : list
    end

    def ol1(elem)
      elem["type"] ||= ol_depth(elem).to_s # feeds ol_label_format
      elem.at(ns("./name")) and
        prefix_name(elem, {}, "", "name") # copy name to fmt-name
    end

    def ol_label(elem)
      id = elem["id"] || elem["original-id"]
      val = @xrefs.anchor(id, :label, false)
      template = ol_label_template(elem)[elem.parent["type"].to_sym]
      node = list_label_node(elem, id, val, template)
      node ? elem.add_first_child(node) : parse_list_label(elem, id, val, template)
    end

    def parse_list_label(elem, id, val, template)
      semx = "<semx element='autonum' source='#{id}'>#{val}</semx>"
      lbl = "<fmt-name>#{template ? template.sub("%", semx) : semx}</fmt-name>"
      elem.add_first_child(lbl)
    end

    # Build the label tree directly when the template is one of the standard
    # shapes and the value needs no entity/markup parsing; avoids a fragment
    # parse per list item. Custom templates and markup values fall back to
    # parse_list_label.
    def list_label_node(elem, id, val, template)
      text = val.to_s
      return nil if text.match?(/[<&]/)

      boxed = %{<span class="fmt-label-boxed">%</span>}
      delim = template && /\A%<span class="([^"]+)">([^<&]*)<\/span>\z/.match(template)
      unless template.nil? || template == boxed || delim
        return nil
      end

      doc = elem.document
      name = doc.create_element("fmt-name")
      semx = list_label_semx(doc, id, text)
      if template == boxed
        span = doc.create_element("span")
        span["class"] = "fmt-label-boxed"
        span.add_child(semx)
        name.add_child(span)
      else
        name.add_child(semx)
        if delim
          span = doc.create_element("span")
          span["class"] = delim[1]
          span.add_child(doc.create_text(delim[2])) unless delim[2].empty?
          name.add_child(span)
        end
      end
      name
    end

    def list_label_semx(doc, id, text)
      semx = doc.create_element("semx")
      semx["element"] = "autonum"
      semx["source"] = id.to_s
      semx.add_child(doc.create_text(text)) unless text.empty?
      semx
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
      id = elem["id"] || elem["original-id"]
      val = bulletless_list?(elem.parent) ? "" : ul_label_value(elem)
      node = list_label_node(elem, id, val, nil)
      node ? elem.add_first_child(node) : parse_list_label(elem, id, val, nil)
    end

    # Semantic list types that suppress list markers (metanorma-pdfa#103):
    # nobullet (metanorma), no-bullet / none (asciidoctor-derived). A
    # bulletless list item carries no label (an empty fmt-name, as for
    # `[none]` ordered lists).
    NO_BULLET_TYPES = %w(nobullet no-bullet none).freeze

    def bulletless_list?(node)
      NO_BULLET_TYPES.include?(node["type"].to_s)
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
      while node.is_a?(Moxml::Element)
        depth += 1 if node.name == "ul" || node.name == "ol"
        node = node.parent
      end
      depth
    end
  end
end
end
