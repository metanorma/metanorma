require_relative "terms_boilerplate"
require_relative "boilerplate_liquid"

module Metanorma
  module Standoc
    module Boilerplate
      include ::Metanorma::Core::Boilerplate

      def norm_ref_preface(ref, isodoc)
        ins = norm_ref_boilerplate_insert_location(ref)
        ins2 = norm_ref_process_boilerplate_note(ref)
        ins2 == :populated and return
        ins2 == :missing or ins = ins2
        refs = ref.elements.select do |e|
          %w(references bibitem).include? e.name
        end
        pref = refs.empty? ? @i18n.norm_empty_pref : @i18n.norm_with_refs_pref
        ins.next = boilerplate_snippet_convert(pref, isodoc)
      end

      def norm_ref_process_boilerplate_note(ref)
        ins2 = ref.at("./note[@type = 'boilerplate']") or return :missing
        if ins2 && ins2.text.strip.downcase == "(default)"
          ins2.children = " "
          ins2.children.first
        else :populated
        end
      end

      def norm_ref_boilerplate_insert_location(ref)
        while (n = ref.parent) && %w(clause references).include?(n.name)
          n.elements.detect do |e|
            !%(title references).include?(e.name) &&
              !e.at("./self::clause[@type = 'boilerplate']") &&
              !e.at("./self::clause[.//references][not(.//clause[not(.//bibitem)])]")
          end and break
          ref = n
        end
        ref.at("./title")
      end

      def dup_with_namespace(elem)
        ret = elem.dup
        # adding a namespace to a deep-copied leptris tree corrupts it
        # (segfault at serialize); flavors without an XML namespace
        # never needed the call
        ns = @conv.xml_namespace
        ret.add_namespace(nil, ns) if ns
        ret
      end

      def boilerplate_isodoc(xmldoc)
        # prevent infinite recursion of asciidoc boilerplate processing
        # in termdef_boilerplate_insert and initial_boilerplate
        xmldoc.at("//metanorma-extension/semantic-metadata/" \
                  "headless[text() = 'true']") and return nil
        @isodoc ||= @conv.isodoc(@lang, @script, @locale)
        @i18n = @isodoc.i18n
        isodoc_bibdata_parse(xmldoc)
        @isodoc
      end

      METADATA_SHELL_EXCLUDED = %w[
        preface sections annex bibliography colophon indexsect
      ].freeze

      def isodoc_bibdata_parse(xmldoc)
        # initialise @isodoc.xrefs, for @isodoc.xrefs.info without
        # deep-copying, serializing, and re-parsing the whole body tree.
        xml = Moxml.parse(metadata_shell_xml(xmldoc))
        @isodoc.bibdata(xml) # do i18n
      end

      def metadata_shell_xml(xmldoc)
        root = xmldoc.root
        ns = @conv.xml_namespace || root.namespace&.href
        has_xmlns = false
        attrs = root.attributes.map do |entry|
          name, val = entry.is_a?(Array) ? [entry[0], entry[1].value] : [entry.name, entry.value]
          has_xmlns = true if name == "xmlns"
          %( #{name}=#{val.encode(xml: :attr)})
        end.join
        ns_attr = ns && !has_xmlns ? %( xmlns=#{ns.encode(xml: :attr)}) : ""
        children = root.children.filter_map do |el|
          next unless el.element?
          next if METADATA_SHELL_EXCLUDED.include?(el.name)

          el.to_xml
        end.join
        "<#{root.name}#{ns_attr}#{attrs}>#{children}</#{root.name}>"
      end

      def unwrap_boilerplate_clauses(xmldoc, xpath)
        xmldoc.xpath(xpath).each do |f|
          f.xpath(".//clause[@type = 'boilerplate'] | " \
                  ".//note[@type = 'boilerplate']").each do |c|
            c.at("./title")&.remove
            c.replace(c.children)
          end
        end
      end

      def boilerplate_cleanup(xmldoc)
        isodoc = boilerplate_isodoc(xmldoc) or return
        had_templates = ::Metanorma::Core::Boilerplate
          .docidentifier_templates?(xmldoc)
        docidentifier_boilerplate_isodoc(xmldoc, isodoc)
        had_templates and refresh_isodoc_bibdata(xmldoc, isodoc)
        termdef_boilerplate_cleanup(xmldoc)
        termdef_boilerplate_insert(xmldoc, isodoc)
        unwrap_boilerplate_clauses(xmldoc, self.class::TERM_CLAUSE)
        if f = xmldoc.at(self.class::NORM_REF)
          norm_ref_preface(f, isodoc)
          unwrap_boilerplate_clauses(f, ".")
        end
        # Non-normative bibliographies (and any other bibliography
        # container) also take [.boilerplate] blocks as ordinary
        # paragraphs, not labelled admonition notes.
        unwrap_boilerplate_clauses(xmldoc, "//bibliography")
        initial_boilerplate(xmldoc, isodoc)
      end

      # Re-seed isodoc state from the now-resolved xmldoc bibdata after
      # docidentifier_boilerplate_isodoc has substituted any
      # +@boilerplate="true"+ Liquid templates. Standoc default just
      # re-runs isodoc_bibdata_parse so any cached i18n / meta state
      # picks up the resolved docidentifier values; flavors that
      # populate richer derived state override to refresh that too
      # (no fleet flavor overrides this today).
      # See https://github.com/metanorma/metanorma/issues/558.
      def refresh_isodoc_bibdata(xmldoc, _isodoc)
        isodoc_bibdata_parse(xmldoc)
      end

      # Standoc-side wrapper around Core::Boilerplate's iterator. The
      # core helper owns the loop body (substitute Liquid + Asciidoc,
      # then splice the inner <p> children back); this wrapper supplies
      # standoc-level kwargs from instance state so existing 2-arg
      # callers do not need to thread them through.
      def docidentifier_boilerplate_isodoc(xmldoc, isodoc)
        super(xmldoc, isodoc,
              lang: @lang, script: @script,
              backend: @conv.backend&.to_sym,
              flush_caches: @flush_caches, localdir: @localdir)
      end

      def initial_boilerplate(xml, isodoc)
        xml.at("//boilerplate") and return
        preface = xml.at("//preface | //sections | //annex | //references") or
          return
        b = boilerplate(xml, isodoc) or return
        preface.previous = b
      end

      def boilerplate_file(_xmldoc)
        ret = File.join(@libdir, "boilerplate.xml")
        File.exist?(ret) ? ret : ""
      end

      def boilerplate(xml, conv)
        # prevent infinite recursion of asciidoc boilerplate processing
        xml.at("//metanorma-extension/semantic-metadata/" \
               "headless[text() = 'true']") and return nil
        file = boilerplate_file(xml)
        file2 = @boilerplateauthority
        @boilerplateauthority &&
          !(Pathname.new @boilerplateauthority).absolute? and
          file2 = File.join(@localdir, @boilerplateauthority)
        resolve_boilerplate_files(process_boilerplate_file(file, conv),
                                  process_boilerplate_file(file2, conv))
      end

      def process_boilerplate_file(filename, conv)
        filename.nil? || filename.empty? and return
        filename = filename.strip
        unless File.exist?(filename)
          @log.add("STANDOC_1", nil, params: [filename])
          return
        end

        b = conv.populate_template(boilerplate_read(filename), nil)
          .gsub(/pass-format:metanorma\[\+\+\+\+\]/, "")
        boilerplate_file_convert(b)
      end

      def resolve_boilerplate_files(built_in, user_add)
        built_in || user_add or return
        built_in && user_add or return to_xml(built_in || user_add)
        merge_boilerplate_files(built_in, user_add)
      end

      def merge_boilerplate_files(built_in, user_add)
        %w(copyright license legal feedback).each do |w|
          resolve_boilerplate_statement(built_in, user_add, w)
          resolve_boilerplate_append(built_in, user_add, w)
        end
        to_xml(built_in)
      end

      def resolve_boilerplate_statement(built_in, user_add, statement)
        b = user_add.at("./#{statement}-statement") or return
        if a = built_in.at("./#{statement}-statement")
          b.text.strip.empty? ? a.remove : a.replace(b)
        else
          built_in << b
        end
      end

      def resolve_boilerplate_append(built_in, user_add, statement)
        b = user_add.at("./#{statement}-statement-append") or return
        if a = built_in.at("./#{statement}-statement")
          resolve_boilerplate_append1(a, b, statement)
        else
          b.name = "#{statement}-statement"
          built_in << b
        end
      end

      def resolve_boilerplate_append1(built_in, user_add, statement)
        if user_add.at("./clause") then built_in << user_add.children
        else
          user_add.name = "clause"
          if user_add["id"].nil? || Metanorma::Utils::guid_anchor?(user_add["id"])
            user_add["anchor"] = "_boilerplate-#{statement}-statement-append"
            add_id(user_add)
          end
          built_in << user_add
        end
      end

      # If Asciidoctor, convert top clauses to tags and wrap in <boilerplate>
      def boilerplate_file_convert(file)
        ret = Moxml.parse(file, strict: false).root and return ret
        boilerplate_file_restructure(file)
      end

      def boilerplate_file_restructure(file)
        ret = adoc2xml(file, @conv.backend&.to_sym)
        # a document of its own: once an element is removed, Moxml no longer
        # finds the others whose namespace was taken off
        ret = Moxml.parse(to_xml(boilerplate_xml_cleanup(ret))).root
        ret.name = "boilerplate"
        boilerplate_top_elements(ret)
        ret
      end

      # Standoc-side wrapper around the metanorma-core helper. Existing
      # 2-arg call sites supply no kwargs and inherit them all from
      # instance state; core's docidentifier_boilerplate_isodoc passes
      # kwargs through and they take precedence.
      def boilerplate_snippet_convert(adoc, isodoc, **kwargs)
        defaults = {
          lang: @lang, script: @script,
          backend: @conv.backend&.to_sym,
          flush_caches: @flush_caches, localdir: @localdir,
        }
        super(adoc, isodoc, **defaults.merge(kwargs))
      end

      # Standoc override of the metanorma-core extension hook.
      # Applies namespace cleanup and externally-sourced footnote separation
      # to a Nokogiri node before the snippet is serialised back into the
      # surrounding document.
      def boilerplate_snippet_cleanup(node)
        boilerplate_xml_cleanup(@conv.separate_numbering_footnotes(node))
      end

      private

      # remove Metanorma namespace, so generated doc containing boilerplate
      # can be queried consistently
      # _\d+ anchor is assigned to titleless clauses, will clash with main doc
      # instances of same
      def boilerplate_xml_cleanup(xml)
        ns = xml.namespace.href
        xml.traverse do |n|
          n.element? or next
          n.namespace&.href == ns and n.namespace = nil
          /^_\d+$/.match?(n["id"]) and add_id(n)
        end
        xml
      end

      def boilerplate_top_elements(xml)
        xml.elements.each do |e|
          (t = e.at("./title") and
           /-statement(-append)?$/.match?(t.text)) or next
          e.name = t.remove.text
          e.keys.each { |a| e.delete(a) } # rubocop:disable Style/HashEachMethods
        end
      end
    end
  end
end
