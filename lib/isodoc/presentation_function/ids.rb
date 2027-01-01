require "digest"

module IsoDoc
  class PresentationXMLConvert < ::IsoDoc::Convert
    def add_id_text(content = nil)
      %(id="#{minted_id(content)}")
    end

    def add_id(elem)
      elem["id"] and return
      hash = Metanorma::Utils.contenthash(elem)
      # an element whose id moved to its copy must not get the same id again
      elem["id"] = minted_id(hash, shaped: hash != elem["original-id"])
    end

    def id_validate(docxml)
      add_missing_presxml_id(docxml)
      repeat_id_validate(docxml) # feeds orig_id_cleanup
      orig_id_cleanup(docxml)
      # Each anchor attribute pair is queried once and the result
      # drives both passes below.
      @anchor_attribute_nodes = anchor_attribute_nodes(docxml, presxml: true)
      idref_validate(docxml)
      contenthash_id_cleanup(docxml)
    ensure
      @anchor_attribute_nodes = nil
    end

    def add_missing_presxml_id(docxml)
      docxml.xpath(ns("//fmt-name | //fmt-title | //fmt-definition | " \
        "//fmt-sourcecode | //fmt-provision")).each do |x|
        add_id(x)
      end
    end

    def repeat_id_validate1(elem)
      if @doc_ids.key?(elem["id"])
        @log&.add("STANDOC_36", elem,
                  params: [elem["id"], @doc_ids[elem["id"]]])
      end
      @doc_ids[elem["id"]] = elem.line_number
    end

    # Every id, with its line, which is nil for an element the conversion added.
    def repeat_id_validate(doc)
      @doc_ids = {}
      doc.xpath("//*[@id]").each do |x|
        repeat_id_validate1(x)
      end
    end

    # if have moved a new GUID id to original-id in copying, move it back to id
    def orig_id_cleanup(docxml)
      @doc_orig_ids = {}
      docxml.xpath("//*[@original-id]").each do |x|
        if !@doc_ids.key?(x["original-id"]) && !x["id"]
          x["id"] = x["original-id"]
          x.delete("original-id")
          @doc_ids[x["id"]] = x.line_number
        else
          @doc_orig_ids[x["original-id"]] = x.line_number
        end
      end
    end

    # Nodes carrying each [element, attribute] pair of
    # Metanorma::Utils.anchor_attributes, in document order. Built once
    # per conversion and shared by idref validation and contenthash
    # rewriting, which used to query every pair twice.
    def anchor_attribute_nodes(docxml, presxml: false)
      Metanorma::Utils.anchor_attributes(presxml: presxml).map do |elem, attr|
        [[elem, attr], docxml.xpath("//xmlns:#{elem}[@#{attr}]").to_a]
      end
    end

    def idref_validate(doc)
      @log or return
      anchor_attribute_index(doc).each do |(_elem, attr), nodes|
        nodes.each do |x|
          idref_validate1(x, attr)
        end
      end
    end

    def anchor_attribute_index(doc)
      @anchor_attribute_nodes || anchor_attribute_nodes(doc, presxml: true)
    end

    def idref_validate1(node, attr)
      node[attr].strip.empty? and return
      @doc_ids.key?(node[attr]) and return
      @doc_orig_ids.key?(node[attr]) and return
      @log.add("ISODOC_1", node, params: [node[attr], node.name])
    end

    def provide_ids(docxml)
      anchor_sanitise(docxml)
      populate_id(docxml)
      add_missing_id(docxml)
    end

    def anchor_sanitise(docxml)
      pairs = Metanorma::Utils.anchor_attributes
      nodes = anchor_element_nodes(docxml, pairs.map(&:first))
      pairs.each do |elem, attr|
        nodes[elem].each do |x|
          x[attr] &&= to_ncname(x[attr])
        end
      end
    end

    def anchor_element_nodes(docxml, names)
      names = names.uniq
      grouped = Hash.new { |h, k| h[k] = [] }
      names.empty? and return grouped
      docxml.xpath(names.map { |name| "//xmlns:#{name}" }.join(" | "))
        .each { |x| grouped[x.name] << x }
      grouped
    end

    def populate_id(docxml)
      docxml.xpath("//*[@id]").each do |x|
        x["semx-id"] = x["id"]
        x["anchor"] and x["id"] = to_ncname(x["anchor"])
      end
    end

    def add_missing_id(docxml)
      docxml.xpath(ns("//source | //modification | //erefstack | //fn | " \
        "//annotation | //floating-title | //li | //executivesummary | " \
        "//preface/abstract | //foreword | //introduction | //annex | " \
        "//acknowledgements | //clause | //references | //terms | " \
        "//preferred | //deprecates | //admitted | //related | " \
        "//expression/name | //letter-symbol/name | //graphical-symbol"))
        .each do |s|
        add_id(s)
      end
    end

    # do not sanitise "#"
    def to_ncname(ident)
      ret = ident.split("#", 2)
      ret.map { |x| Metanorma::Utils::to_ncname(x) }.join("#")
    end

    def contenthash_id_cleanup(docxml)
      add_new_contenthash_id(docxml, @new_ids)
      xref_new_contenthash_id(docxml, @new_ids)
    end

    def add_new_contenthash_id(docxml, ids)
      suffix = "" # for disambiguation in Metanorma Collections
      docxml["document_suffix"] and suffix = "_#{docxml['document_suffix']}"
      %w(original-id id).each do |k|
        docxml.xpath("//*[@#{k}]").each do |x|
          ids.has_key?(x[k]) or next
          new_id = Metanorma::Utils::contenthash(x) + suffix
          ids[x[k]] = new_id
          x[k] = new_id
        end
      end
    end

    def xref_new_contenthash_id(docxml, ids)
      anchor_attribute_index(docxml).each do |(_elem, attr), nodes|
        nodes.each do |x|
          ids.has_key?(x[attr]) or next
          ids[x[attr]] or next
          x[attr] = ids[x[attr]]
        end
      end
    end

    private

    # Ids minted during Presentation XML conversion are derived from
    # content at mint time, carrying the same MD5/UUID shaping as
    # Metanorma::Utils.contenthash. They are therefore stable across
    # runs of the same input, and contenthash_id_cleanup converges them
    # unchanged in the steady state. Seeds recurring within one compile
    # are disambiguated by a deterministic re-hash, so minted ids stay
    # unique; call sites without content (inherited flavors) fall back
    # to the deterministic mint ordinal.
    def minted_id(seed, shaped: false)
      count = @minted_seeds[seed] += 1
      id = if count > 1
             contenthash_str("#{seed}\t#{count}")
           elsif shaped
             seed
           else
             contenthash_str(seed.to_s)
           end
      @new_ids[id] = nil
      id
    end

    def contenthash_str(str)
      Digest::MD5.hexdigest(str)
        .sub(/^(.{8})(.{4})(.{4})(.{4})(.{12})$/, "_\\1-\\2-\\3-\\4-\\5")
    end
  end
end
