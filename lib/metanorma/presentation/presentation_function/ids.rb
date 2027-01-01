require "digest"

module Metanorma
  module Presentation
  class XMLConvert < ::Metanorma::Presentation::Convert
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
      idref_validate(docxml)
      contenthash_id_cleanup(docxml)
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

    def idref_validate(doc)
      @log or return
      checks = Metanorma::Utils.anchor_attributes(presxml: true)
      by_name = {}
      checks.each do |elem, attr|
        (by_name[elem] ||= []) << attr
      end
      found = Hash.new { |hash, key| hash[key] = [] }
      doc.each_node do |x|
        next unless x.element?

        attrs = by_name[x.name] or next
        attrs.each do |attr|
          found[[x.name, attr]] << x unless x[attr].nil?
        end
      end
      checks.each do |elem, attr|
        found[[elem, attr]].each { |x| idref_validate1(x, attr) }
      end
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
      Metanorma::Utils::anchor_attributes.each do |a|
        docxml.xpath("//xmlns:#{a[0]}").each do |x|
          x[a[1]] &&= to_ncname(x[a[1]])
        end
      end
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
      return if ids.empty?

      checks = Metanorma::Utils.anchor_attributes(presxml: true)
      by_name = {}
      checks.each do |elem, attr|
        (by_name[elem] ||= []) << attr
      end
      docxml.each_node do |x|
        next unless x.element?

        attrs = by_name[x.name] or next
        attrs.each do |attr|
          value = x[attr]
          next if value.nil?

          replacement = ids[value] or next
          x[attr] = replacement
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
end
