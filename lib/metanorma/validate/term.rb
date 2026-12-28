#require "iev"

module Metanorma
  module Standoc
    class Validate
      module Term
        SOURCELOCALITY = "./origin//locality[@type = 'clause']/" \
                         "referenceFrom".freeze
=begin
        def init_iev
          # Treat empty string as falsy (set by Asciidoctor for some attributes)
          return nil if @no_isobib && !@no_isobib.empty?

          @iev and return @iev
          begin
            # Same check: only initialize if not explicitly disabled
            unless @no_isobib && !@no_isobib.empty?
              @iev = ::Iev::Db.new(@iev_globalname,
                                   @iev_localname)
            end
          rescue StandardError => e
            warn "IEV initialization failed: #{e.class}: #{e.message}"
            warn "  Global cache: #{@iev_globalname.inspect}"
            warn "  Local cache: #{@iev_localname.inspect}"
            warn "  Backtrace: #{e.backtrace[0..2].join("\n  ")}" if e.backtrace
            @iev = nil
          end
          @iev
        end

        # Functionality currently disabled, Electropedia blocking Github Actions
        def iev_validate(xmldoc)
          @iev = init_iev
          unless @iev
            warn "IEV validation unavailable!"
            return
          end
          xmldoc.xpath("//term").each do |t|
            t.xpath("./source | ./preferred/source | ./admitted/source | " \
              "./deprecates/source | ./related/source").each do |src|
              (/^IEC[  ]60050-/.match(src.at("./origin/@citeas")&.text) &&
            loc = src.xpath(SOURCELOCALITY)&.text) or next
              iev_validate1(t, loc, xmldoc)
            end
          end
        end

        def iev_validate1(term, loc, xmldoc)
          iev = @iev.fetch(loc,
                           xmldoc.at("//language")&.text || "en")
          unless iev
            warn "IEV retrieval of #{loc} failed!"
            return
          end
          pref = term.xpath("./preferred//name").inject([]) do |m, x|
            m << x.text&.downcase
          end
          pref.include?(iev.downcase) or
            @log.add("STANDOC_22", term, params: [pref[0], loc, iev])
        end
=end
        def concept_validate(doc, tag, refterm)
          concept_validate_ids(doc)
          doc.xpath("//#{tag}/xref").each do |x|
            @concept_ids[x["target"]] and next
            @log.add("STANDOC_23", x,
                     params: [concept_validate_msg(doc, tag, refterm, x)])
          end
        end

        def concept_validate_ids(doc)
          @concept_ids ||= doc.xpath("//term | //definitions//dt")
            .each_with_object({}) { |x, m| m[x["anchor"]] = true }
          @concept_terms_tags ||= doc.xpath("//terms")
            .each_with_object({}) { |t, m| m[t["anchor"]] = true }
          nil
        end

        def concept_validate_msg(_doc, tag, refterm, xref)
          t = @doc_ids.dig(xref["target"], :anchor) || xref["target"]
          ret = <<~LOG
            #{tag.capitalize} #{xref.at("../#{refterm}")&.text} is pointing to #{t}, which is not a term or symbol
          LOG
          if @concept_terms_tags[xref["target"]]
            ret = ret.strip
            ret += ". Did you mean to point to a subterm?"
          end
          ret
        end

        def preferred_validate(doc)
          ret = doc.xpath("//term").each_with_object({}) do |t, m|
            prefix = t.at("./domain")&.text
            t.xpath("./preferred//name").each do |n|
              ret = designation_text(n)
              # A GB cleanup duplicates each designation into zh and en
              # copies and strips the other script's text; an English-only
              # term's zh copy is blank and must not count as a duplicate.
              ret.strip.empty? and next
              prefix and ret = "<#{prefix}> #{ret}"
              m[ret] ||= []
              m[ret] << t
            end
          end
          preferred_validate_report(ret)
        end

        # The designation text excludes nested index entries: <name> carries
        # an <index><primary> duplicate of its own text, and counting that
        # text doubled every designation ("Term abstract test methodabstract
        # test method occurs twice...", metanorma-iso#1681).
        def designation_text(name)
          return name.text unless name.at("./index")

          stripped = name.dup
          stripped.xpath("./index").each(&:remove)
          stripped.text
        end

        def preferred_validate_report(terms)
          terms.each do |k, v|
            v.size > 1 or next
            loc = v.map { |x| x["anchor"] }.join(", ")
            @log.add("STANDOC_24", v.first, params: [k, loc])
          end
        end

        def find_illegal_designations(xmldoc)
          xmldoc.xpath("//preferred | //admitted | //deprecates")
            .each_with_object({}) do |d, m|
              d.ancestors.detect { |x| x.name == "terms" } and next
              c = d.ancestors.detect do |x|
                section_containers.include?(x.name)
              end
              c["id"] or add_id(c["id"])
              m[c["id"]] ||= { clause: c, designations: [] }
              m[c["id"]][:designations] << d
          end
        end

        def termsect_validate(xmldoc)
          errors = find_illegal_designations(xmldoc)
          errors.each_value do |v|
            desgns = v[:designations].map do |x|
              @c.encode(x.text.strip, :basic, :hexadecimal)
            end.join(", ")
            @log.add("STANDOC_25", v[:clause], params: [desgns])
          end
        end
      end
    end
  end
end
