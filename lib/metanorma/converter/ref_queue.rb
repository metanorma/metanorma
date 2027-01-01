module Metanorma
  module Standoc
    module Refs
      def reference(node)
        refs = node.items.each_with_object([]) do |b, m|
          m << reference1code(b.text, node)
        end
        reference_populate(reference_normalise(refs))
      end

      def reference_normalise(refs)
        refs.each do |r|
          r[:code] = @c.decode(r[:code])
            .gsub("\u2009\u2014\u2009", " -- ").strip
        end
      end

      def reference_populate(refs)
        @biblio_cutoff and
          refs.each { |r| r[:publication_date_before] = @biblio_cutoff }
        ret = reference_queue(*references_fetch(refs))
        joint_prep = joint_entries_prep(ret)
        out = references2xml(ret)
        joint_entries(out, joint_prep).compact.map { |x| to_xml(x) }.join
      end

      def references2xml(ret)
        out = ret.map do |b|
          b.nil? ? nil : noko { |xml| reference1out(b, xml) }
        end
        # an entry that is not a reference is empty: it has been warned about
        out.map { |x| x.to_s.strip.empty? ? nil : Moxml.parse(x).root }
      end

      def references_fetch(refs)
        i = 0
        seen = {}
        ret = refs.each_with_object(Queue.new) do |ref, res|
          idx = ref[:code] + (ref[:match] ? ref[:match][:anchor] : "")
          seen[idx] and next
          i = references_fetch1(ref, res, i)
          /[A-Za-z]/.match?(idx) and seen[idx] = true
        end
        [ret, i]
      end

      def references_fetch1(ref, res, index)
        ref = ref.merge(ord: index)
        if unresolved_xref_code?(ref[:code])
          res << [ref, index, nil]
          index + 1
        else
          fetch_ref_async(ref, index, res)
        end
      end

      def reference_queue(results, size)
        (1..size).each.with_object([]) do |_, m|
          ref, i, doc = results.pop
          m[i.to_i] = { ref: }
          if doc.is_a?(Relaton::RequestError)
            @log.add("STANDOC_40", nil, params: [ref[:code]])
          else m[i.to_i][:doc] = doc
          end
        end
      end

      def joint_entries(out, joint_prep)
        joint_prep.each do |k, v|
          v[:merge]&.each do |i|
            merge_entries(out[k], out[i]) and out[i] = nil
          end
          v[:dual]&.each do |i|
            dual_entries(out[k], out[i]) and out[i] = nil
          end
        end
        out
      end

      # append publishers docids of add to base
      def merge_entries(base, add)
        merge_publishers(base, add)
        merge_docids(base, add)
        merge_urls(base, add)
      end

      def merge_publishers(base, add)
        ins = base.at("//contributor[last()]") || base.children[-1]
        add.xpath("//contributor[role/@type = 'publisher']").reverse_each do |p|
          ins.next = p
        end
      end

      def merge_docids(base, add)
        ins = base.at("//docidentifier[last()]")
        [ins, add].each do |v|
          v.at("//docidentifier[@primary = 'true']") or
            v.at("//docidentifier")["primary"] = true
        end
        add.xpath("//docidentifier").reverse_each do |p|
          ins.next = p
        end
      end

      def merge_urls(base, add)
        ins = base.at("./uri[last()]") || base.at("./title[last()]")
        add.xpath("./uri").reverse_each do |p|
          ins.next = p
        end
      end

      def dual_entries(base, add)
        ins = docrelation_insert(base)
        ins.next = "<relation type='hasReproduction'>#{to_xml(add)}</relation>"
      end

      def docrelation_insert(base)
        %w(relation copyright status abstract locale language note version
           edition contributor date docnumber docidentifier).each do |v|
          r = base.at("//#{v}[last()]") and return r
        end
      end

      JOINT_REFS = %i(merge dual).freeze

      def joint_entries_prep(out)
        out.each_with_object({}) do |r, m|
          JOINT_REFS.each do |v|
            if i = r&.dig(:ref, :"#{v}_into")
              m[i] ||= { "#{v}": [] }
              m[i][v][r[:ref][:merge_order]] = r[:ref][:ord]
            end
          end
        end
      end

      def global_ievcache_name
        "#{Dir.home}/.iev/cache"
      end

      def local_ievcache_name(cachename)
        cachename.nil? and return nil
        cachename += "_iev" unless cachename.empty?
        cachename = "iev" if cachename.empty?
        "#{cachename}/cache"
      end

      def fetch_ref(xml, code, year, **opts)
        opts[:no_year] and return nil
        _, code = extract_balanced_parentheses(code)
        hit = fetch_ref1(code, year, opts) or return nil
        xml.parent.add_child(smart_render_xml(hit, code, opts))
        xml
      rescue Relaton::RequestError
        @log.add("STANDOC_40", nil, params: [code])
        nil
      end

      def supply_ref_prefix(ret)
        ret
      end

      def fetch_ref1(code, year, opts)
        code = supply_ref_prefix(code)
        if opts[:localfile]
          @local_bibdb.get(code, opts[:localfile])
        else bibdb&.fetch(code, year, opts)
        end
      end

      def unfetchable_ref_code?(ref)
        ref[:code].nil? || ref[:code].empty? || ref[:no_year] ||
          /^\(.+\)$/.match?(ref[:code]) ||
          (@no_isobib && !ref[:localfile]) ||
          unresolved_xref_code?(ref[:code])
      end

      # metanorma#1310: a code that reproduces an unanchored xref/eref
      # target (directly, or through Pubid normalisation of a URN target)
      # is not a bibliographic citation whose relaton fetch should be
      # attempted. Escalating it turns a markup defect into network
      # lookups; the target is reported once as an unresolved
      # cross-reference by the cleanup pass instead.
      def unresolved_xref_code?(code)
        return false if code.nil? || code.empty?

        code = code.to_s
        @refids&.include?(code) and return false
        @unresolved_xref_targets&.key?(code) and return true
        xref_target_code_candidates.key?(code)
      end

      def xref_target_code_candidates
        @xref_target_code_candidates ||=
          unresolved_xref_candidate_targets.each_with_object({}) do |t, m|
            m[t] = true
            xref_target_pubid_codes(t).each { |c| m[c] = true }
          end
      end

      def unresolved_xref_candidate_targets
        keys = []
        keys.concat(@xref_targets&.keys || [])
        keys.concat(@unresolved_xref_targets&.keys || [])
        keys.uniq
      end

      def xref_target_pubid_codes(target)
        forms = [target]
        target.match?(/\Aurn_/i) and forms << target.gsub("_", ":")
        forms.filter_map { |f| xref_target_pubid_code(f) }.uniq
      end

      # Target prefixes that no Pubid flavor reads as an identifier
      NON_IDENTIFIER_TARGET = /\Aexpress:/

      # Memoised apart from the candidate list, which is rebuilt on every
      # newly tracked target: a failed Pubid parse is expensive.
      def xref_target_pubid_code(target)
        target.include?(":") or return nil
        NON_IDENTIFIER_TARGET.match?(target) and return nil
        @xref_target_pubid_code ||= {}
        @xref_target_pubid_code.fetch(target) do
          @xref_target_pubid_code[target] = parse_xref_target(target)
        end
      end

      def parse_xref_target(target)
        require "pubid"
        Pubid.parse(target).to_s
      rescue StandardError
        nil
      end

      def track_xref_target(target)
        target.nil? || target.empty? and return
        @xref_targets ||= {}
        @xref_targets[target] = true
        @xref_target_code_candidates = nil
      end

      # A bibliography anchor the document's cross-references may cite: the
      # xref cleanup turns a cross-reference to it into a bibliographic
      # reference. The Asciidoctor front end registers these as it converts
      # the bibliography anchors; a front end that builds the bibliography
      # otherwise registers them here.
      def track_refid(target)
        target.nil? || target.empty? and return
        @refids << target
      end

      def record_unresolved_xref_targets(targets)
        @unresolved_xref_targets ||= {}
        targets.each { |t| @unresolved_xref_targets[t] = true }
        @xref_target_code_candidates = nil
      end

      def fetch_ref_async(ref, idx, res)
        ref[:code] &&= supply_ref_prefix(ref[:code])
        if unfetchable_ref_code?(ref)
          res << [ref, idx, nil]
          idx += 1
        elsif ref[:localfile]
          res << [ref, idx, @local_bibdb.get(ref[:code], ref[:localfile])]
          idx += 1
        else idx = fetch_ref_async1(ref, idx, res)
        end
        idx
      end

      def fetch_ref_async1(ref, idx, res)
        bibdb.fetch_async(ref[:code], ref[:year], ref) do |doc|
          res << [ref, idx, doc]
        end
        fetch_ref_async_dual(ref, idx, idx + 1, res)
      end

      def fetch_ref_async_dual(ref, orig, idx, res)
        JOINT_REFS.each do |m|
          ref.dig(:analyse_code, m)&.each_with_index do |code, i|
            bibdb.fetch_async(code, nil, ref.merge(ord: idx)) do |doc|
              res << [ref.merge("#{m}_into": orig, merge_order: i, ord: idx),
                      idx, doc]
            end
            idx += 1
          end
        end
        idx
      end

      def smart_render_xml(xml, code, opts)
        xml.respond_to? :to_xml or return nil
        # Relaton records may carry HTML named entities (e.g. &eacute;)
        # that are not XML entities. Left in place, libxml reports a
        # parse error and its error recovery stops resolving XML entity
        # references in the rest of the document, corrupting subsequent
        # escaped markup (&lt;tab/&gt; -> tab/).
        rendered = Metanorma::Utils.numeric_escapes(
          xml.to_xml(lang: opts[:lang]),
        )
        xml = Moxml.parse(rendered, strict: false)
        emend_biblio(xml, code, opts)
        xml.xpath("//date").each { |d| Metanorma::Utils::endash_date(d) }
        xml.traverse do |n|
          n.text? and n.content = Metanorma::Utils::smartformat(n.text)
        end
        xml.to_xml.sub(/<\?[^>]+>/, "")
      end

      def use_retrieved_relaton(item, xml)
        xml.parent.add_child(smart_render_xml(item[:doc], item[:ref][:code],
                                              item[:ref]))
        use_my_anchor(xml, item[:ref][:match][:anchor],
                      amend: item.dig(:ref, :analyse_code, :amend),
                      hidden: item.dig(:ref, :analyse_code, :hidden),
                      dropid: item.dig(:ref, :analyse_code, :dropid),
                      nostatus: item.dig(:ref, :analyse_code, :nostatus))
      end

      def init_bib_caches(node)
        @bibdb = nil
        @bibdb_options = nil
        @no_isobib and return
        global = !@no_isobib_cache && !node.attr("local-cache-only")
        local = local_cache_dir(node)
        local = nil if @no_isobib_cache
        flush_bib_caches_force(node) if node.attr("flush-caches") &&
          @no_isobib_cache
        @bibdb_options = {
          local_cache: local,
          flush_caches: node.attr("flush-caches"),
          global_cache: global,
        }
        @bibdb = Relaton::Db.init_bib_caches(**@bibdb_options) if
          node.attr("flush-caches")
      end

      # The Relaton database is built on first use: creating it initializes
      # Relaton's flavor registry, which a document with no bibliography
      # never needs.
      def bibdb
        @bibdb ||= @bibdb_options &&
          Relaton::Db.init_bib_caches(**@bibdb_options)
      end

      # The local bibliographic cache belongs to the document, not to
      # wherever the compile was invoked from (metanorma#627): an empty
      # `:local-cache:`/`:local-cache-only:` attribute anchors the cache
      # at the docfile's directory (docfile/relaton/cache) instead of the
      # process working directory, and a relative path is resolved against
      # the docfile directory. Absolute paths pass through untouched.
      def local_cache_dir(node)
        local = node.attr("local-cache") || node.attr("local-cache-only")
        return local if local.nil?

        docfile = node.attributes["docfile"]
        return local unless docfile

        File.expand_path(local.empty? ? "relaton" : local,
                         File.dirname(docfile))
      end

      # `:flush-caches:` must clear stale cache state regardless of whether
      # `:no-isobib-cache:` disables caching for *this* compile. When both
      # are set, the `Relaton::Db.init_bib_caches` path no-ops on the flush
      # (because it has no cache paths to flush), leaving any previously
      # cached entries on disk for the next compile that DOES have caching
      # enabled to pick up. Force-flush the conventional cache locations
      # here so the flag does what its name says.
      # Source issue: https://github.com/relaton/relaton-iso/issues/181
      def flush_bib_caches_force(node)
        FileUtils.rm_rf "#{Dir.home}/.relaton/cache"
        lcache_name = node.attr("local-cache") || node.attr("local-cache-only")
        if lcache_name
          base = lcache_name.to_s.empty? ? "relaton" : lcache_name
          FileUtils.rm_rf "#{base}/cache"
        end
      end

      # Treat empty strings as falsy (they're set by Asciidoctor for some attributes)
      def init_iev_caches(node)
        no_cache = @no_isobib_cache && !@no_isobib_cache.empty?
        no_bib = @no_isobib && !@no_isobib.empty?
        unless no_cache || no_bib
          node.attr("local-cache-only") or
            @iev_globalname = global_ievcache_name
          @iev_localname = local_ievcache_name(node.attr("local-cache") ||
                                               node.attr("local-cache-only"))
          if @flush_caches
            FileUtils.rm_f @iev_globalname unless @iev_globalname.nil?
            FileUtils.rm_f @iev_localname unless @iev_localname.nil?
          end
        end
        # @iev = Iev::Db.new(globalname, localname) unless @no_isobib
      end
    end
  end
end
