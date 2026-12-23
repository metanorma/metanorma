require "asciidoctor"
require "tempfile"
require "uuidtools"
require "htmlentities"
require "nokogiri"
require "moxml"

module Nokogiri
  module XML
    class Node
      def add_first_child(content)
        if children.empty?
          add_child(content)
        else
          children.first.previous = content
        end
        self
      end
    end
  end
end

module Metanorma
  module Utils
    NOKOHEAD = <<~HERE.freeze
      <!DOCTYPE html SYSTEM
      "http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd">
      <html xmlns="http://www.w3.org/1999/xhtml">
      <head> <title></title> <meta charset="UTF-8" /> </head>
      <body> </body> </html>
    HERE

    # Calls a NOKOHEAD template serves before it is retired and re-parsed.
    # A Nokogiri document keeps every node wrapper built against it for
    # the document's lifetime (its node cache), and noko's nodes are garbage
    # the moment the fragment is serialised to a string — so a template
    # shared for the whole process retained every node ever built through
    # noko: tens of millions of slots across a collection render, the GC
    # marking set every worker thread walked (metanorma/metanorma#748).
    # Retiring the template drops its whole cache at once; a node still in
    # use keeps its own document alive. Re-parsing costs ~8µs, amortised
    # over 256 calls to under 0.1% of a 13µs noko call.
    NOKO_TEMPLATE_CALLS = 256

    class << self
      # The parsed NOKOHEAD scaffold, shared by noko fragments for
      # NOKO_TEMPLATE_CALLS calls, then re-parsed (see the constant).
      # The counter is approximate under concurrent callers (the member
      # render pool), which only shifts a retirement by a few calls.
      def noko_template
        if @noko_template.nil? || @noko_template_calls >= NOKO_TEMPLATE_CALLS
          @noko_template = ::Nokogiri::XML.parse(NOKOHEAD)
          @noko_template_calls = 0
        end
        @noko_template_calls += 1
        @noko_template
      end

      def attr_code(attributes)
        attributes.compact.transform_values do |v|
          v.is_a?(String) ? HTML_ENTITIES.decode(v) : v
        end
      end

      # block for processing XML document fragments as XHTML,
      # to allow for HTMLentities
      # Unescape special chars used in Asciidoctor substitution processing
      # The template document is parsed once per NOKO_TEMPLATE_CALLS calls
      # (see the constant): noko runs for every inline element and block a
      # converter emits (a metanorma plateau compile measured 73k calls),
      # and re-parsing NOKOHEAD per call minted a fresh HTML-skeleton
      # Document per call — 75k retained documents with their node caches,
      # a top memory consumer of large compiles — while never re-parsing
      # retained every noko node in one cache (metanorma#748). Fragments
      # off the shared document are independent trees.
      def noko(_script = "Latn", &block)
        # DocumentFragment.new without input skips the per-call parse:
        # fragment("") minted a ParseOptions and ran a parse pass on
        # the empty string for every call (73k per plateau compile,
        # 30% of this method's wall time, measured). The built
        # serialization is byte-identical.
        fragment = Nokogiri::XML::DocumentFragment.new(noko_template)
        ::Nokogiri::XML::Builder.with fragment, &block
        fragment
          .to_xml(encoding: "UTF-8", indent: 0,
                  save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
          .gsub("&#150;", "\u0096").gsub("&#151;", "\u0097")
          .gsub("&#x96;", "\u0096").gsub("&#x97;", "\u0097")
      end

      # By default, carriage return in source translates to whitespace;
      # but in CJK, it does not.  (Non-CJK text \n CJK)
      def line_sanitise(ret)
        ret.size == 1 and return ret
        (0...(ret.size - 1)).each do |i|
          last = firstchar_xml(ret[i].reverse)
          nextfirst = firstchar_xml(ret[i + 1])
          cjk1 = /#{CJK}/o.match?(last)
          cjk2 = /#{CJK}/o.match?(nextfirst)
          text1 = /[^\p{Z}\p{C}]/.match?(last)
          text2 = /[^\p{Z}\p{C}]/.match?(nextfirst)
          cjk1 && (cjk2 || !text2) and next
          !text1 && cjk2 and next
          ret[i] += " "
        end
        ret
      end

      # need to deal with both <em> and its reverse string, >me<
      def firstchar_xml(line)
        m = /^([<>][^<>]+[<>])*(.)/.match(line) or return ""
        m[2]
      end

      def noko_html(&block)
        # Fragments off the shared template are independent trees, like in
        # #noko: duplicating the whole scaffold document per call buys
        # nothing and copies every node of it. No-input new skips the
        # per-call parse, as in #noko.
        fragment = Nokogiri::XML::DocumentFragment.new(noko_template)
        ::Nokogiri::XML::Builder.with fragment, &block
        fragment.to_xml(encoding: "UTF-8", indent: 0,
                        save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
          .lines.map do |l|
          l.gsub(/\s*\n/, "")
        end
      end

      def to_xhtml_fragment(xml)
        doc = ::Nokogiri::XML.parse(NOKOHEAD)
        doc.fragment(xml)
      end

      # The same few XPaths are rewritten millions of times in one build, so
      # keep each result. Bounded, because some XPaths embed ids.
      NS_CACHE_LIMIT = 10_000

      def ns(xpath)
        # The main Ractor keeps the cache in the module ivar; a non-main
        # Ractor cannot, so it keeps its own in a Thread-local slot.
        cache = if Ractor.current == Ractor.main
                  @ns_cache ||= {}
                else
                  Thread.current[:metanorma_ns_cache] ||= {}
                end
        cached = cache[xpath] and return cached.dup

        cache.clear if cache.size >= NS_CACHE_LIMIT
        # return the local: another render thread may clear the cache
        result = rewrite_ns(xpath).freeze
        cache[xpath] = result
        result.dup
      end

      def rewrite_ns(xpath)
        xpath.gsub(%r{/([a-zA-Z])}, "/xmlns:\\1")
          .gsub(%r{::([a-zA-Z])}, "::xmlns:\\1")
          .gsub(%r{\[([a-zA-Z][a-z0-9A-Z@/-]* ?=)}, "[xmlns:\\1")
          .gsub(%r{\[([a-zA-Z][a-z0-9A-Z@/-]*[/\[\]])}, "[xmlns:\\1")
      end

      def numeric_escapes(xml)
        c = HTML_ENTITIES
        xml.split(/(&[^ \r\n\t#&;]+;)/).map do |t|
          if /^(&[^ \t\r\n#;]+;)/.match?(t)
            c.encode(c.decode(t), :hexadecimal)
          else t
          end
        end.join
      end

      # if the contents of node are blocks, output them to out;
      # else, wrap them in <p>
      def wrap_in_para(node, out)
        if node.blocks? then out << node.content
        else
          out.p { |p| p << node.content }
        end
      end

      # convert definition list term/value pair into Nokogiri XML attribute
      def dl_to_attrs(elem, dlist, name)
        e = dlist.at("./dt[text()='#{name}']") or return
        val = e.at("./following::dd/p") || e.at("./following::dd") or return
        elem[name] = val.text
      end

      # convert definition list term/value pairs into Nokogiri XML elements
      def dl_to_elems(ins, elem, dlist, name)
        a = elem.at("./#{name}[last()]")
        ins = a if a
        dlist.xpath("./dt[text()='#{name}']").each do |e|
          ins = dl_to_elems1(e, name, ins)
        end
        ins
      end

      def dl_to_elems1(term, name, ins)
        v = term.at("./following::dd")
        e = v.elements and e.size == 1 && e.first.name == "p" and v = e.first
        v.name = name
        ins.next = v
        ins.next
      end

      def case_transform_xml(xml, kase)
        x = Nokogiri::XML("<root>#{xml}</root>")
        x.traverse do |e|
          e.text? or next
          e.replace(e.text.send(kase))
        end
        x.root.children.to_xml
      end
    end
  end
end
