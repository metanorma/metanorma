require "base64"

module IsoDoc
  class PresentationXMLConvert < ::IsoDoc::Convert
    SVG = { "m" => "http://www.w3.org/2000/svg" }.freeze

    def figure(docxml)
      docxml.xpath("//m:svg", SVG).each { |f| svg_wrap(f) }
      docxml.xpath(ns("//image")).each { |f| svg_extract(f) }
      docxml.xpath(ns("//figure")).each { |f| figure1(f) }
      docxml.xpath(ns("//svgmap")).each { |s| svgmap_extract(s) }
      imageconvert(docxml)
      docxml.xpath("//m:svg", SVG).each { |f| svg_scale(f) }
    end

    # Create the wrapper in the document so it doesn't inherit the SVG
    # namespace as it would if parsed from a markup string around the svg.
    def svg_wrap(elem)
      elem.parent.name == "image" and return
      image = elem.document.create_element("image")
      image["src"] = ""
      image["mimetype"] = "image/svg+xml"
      image["height"] = "auto"
      image["width"] = "auto"
      svg_alt_fonts(image, elem.parent)
      elem.wrap(image)
    end

    def svg_alt_fonts(image, source)
      source.name == "altsource" or return
      fonts = source["fonts"] || source.parent["fonts"]
      image["fonts"] = fonts if fonts
    end

    def svg_scale(elem)
      elem.remove_attribute("preserveaspectratio")
      elem["preserveAspectRatio"] = "xMidYMin slice"
    end

    def svgmap_extract(elem)
      if elem.at(ns("./figure"))
        if n1 = elem.next_element
          n1.name == "semx" && n1["element"] == "svgmap" and return
        end

        n = semx_fmt_dup(elem)
        n.xpath(ns("./target")).each(&:remove)
        elem.add_next_sibling(n.to_xml)
      end
    end

    def imageconvert(docxml)
      docxml.xpath(ns("//image")).each do |f|
        eps2svg(f)
        svg_emf_double(f)
      end
    end

    def svg_extract(elem)
      return unless %r{^data:image/svg\+xml;}.match?(elem["src"])
      return if elem.at("./m:svg", SVG)

      svg = Base64.strict_decode64(elem["src"]
        .sub(%r{^data:image/svg\+xml;(charset=[^;]+;)?base64,}, ""))
      x = elem.context.parse_fragment(
        svg.sub(/\A<\?xml[^<>]*>\n?/, ""),
      )
      elem["src"] = ""
      elem.children = x
    end

    def subfigure_delim
      i18n_delim("subfigure", "")
    end

    def figure_delim(_elem)
      i18n_delim("figure", block_delim)
    end

    def figure_name(elem)
      "<span class='fmt-element-name'>#{figure_label(elem)}</span> "
    end

    def figure1(elem)
      elem["class"] == "pseudocode" || elem["type"] == "pseudocode" and
        return sourcecode1(elem)
      figure_fn(elem)
      figure_key(elem.at(ns("./key")))
      multilingual_caption(elem) { figure_caption(elem) }
    end

    def figure_caption(elem)
      a = figure_caption_autonum(elem)
      a && figure_label?(elem) and s = "#{figure_name(elem)}#{a}"
      [l10n(s&.strip), { caption: figure_delim(elem) }]
    end

    def figure_caption_autonum(elem)
      lbl = @xrefs.anchor(elem["id"] || elem["original-id"], :label, false)
      lbl or return
      a = autonum(elem["id"] || elem["original-id"], lbl)
      elem.at("./ancestor::xmlns:figure") and a += subfigure_delim
      a
    end

    def figure_label?(elem)
      elem.at(ns("./figure")) && !elem.at(ns("./name")) and return false
      true
    end

    def figure_label(elem)
      klass = elem["class"] || "figure"
      klasslbl = @i18n.get[klass] || klass
      lower2cap klasslbl
    end

    def figure_key(dlist)
      dlist or return
      dlist["class"] = "formula_dl"
      dlist.at(ns("./name")) and return
      dlist.children.first.previous = "<name>#{@i18n.key}</name>"
    end

    def eps2svg(img)
      return unless eps?(img["mimetype"])

      img["mimetype"] = "image/svg+xml"
      if src = eps_to_svg(img)
        img["src"] = src
        img.children = ""
      end
    end

    def svg_emf_double(img)
      if emf?(img["mimetype"])
        img = emf_encode(img)
        # img.children.first.previous = emf_to_svg(img)
        img.add_first_child emf_to_svg(img)
      elsif img["mimetype"] == "image/svg+xml"
        src = svg_to_emf(img) or return
        img.add_child("<emf/>")
        img.elements.last["src"] = src
      end
    end

    def emf_encode(img)
      svg_prep(img)
      img.children = "<emf src='#{img['src']}'/>"
      img["src"] = ""
      img
    end

    def svg_prep(img)
      img["mimetype"] = "image/svg+xml"
      %r{^data:}.match?(img["src"]) or
        img["src"] = Vectory::Emf.from_path(img["src"]).to_uri.content
    end

    def emf_to_svg(img)
      datauri_src = img.at(ns("./emf/@src")).text
      Vectory::Emf.from_datauri(datauri_src)
        .to_svg
        .content
        .sub(/<\?[^>]+>/, "")
    end

    def eps_to_svg(node)
      if !node.text.strip.empty? || %r{^data:}.match?(node["src"])
        return eps_to_svg_from_node(node)
      end

      target_path = imgfile_suffix(node["src"], "svg")
      return target_path if File.exist?(target_path)

      eps_to_svg_from_node(node, target_path)
    end

    def eps_to_svg_from_node(node, target_path = nil)
      svg = Vectory::Eps.from_node(node).to_svg
      return svg.write(target_path).path if target_path

      svg.write.path
    end

    def svg_to_emf(node)
      @output_formats[:doc] or return
      svg_impose_height_attr(node)
      node.elements&.first&.name == "svg" || %r{^data:}.match?(node["src"]) and
        return svg_to_emf_from_node(node)
      target_path = imgfile_suffix(node["src"], "emf")
      File.exist?(target_path) and return target_path
      svg_to_emf_from_node(node, target_path)
    end

    def svg_to_emf_from_node(node, target_path = nil)
      emf = Vectory::Svg.from_node(node).to_emf
      return emf.write(target_path).to_uri.content if target_path

      emf.to_uri.content
    end

    def svg_impose_height_attr(node)
      e = node.elements&.first or return
      (e.name == "svg" &&
        (!node["height"] || node["height"] == "auto")) or return
      node["height"] = e["height"]
      node["width"] = e["width"]
    end

    # used downstream to load svg images inline
    # directory can be string, or array
    def svg_load(directory, filename)
      dir = File.join(@libdir, "html", *directory)
      filename = File.join(dir, filename)
      File.exist?(filename) or return
      file = File.read(filename) or return
      file.sub(
        '<?xml version="1.0" encoding="UTF-8"?>', ""
      )
    end
  end
end
