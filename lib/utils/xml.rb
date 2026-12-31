require "asciidoctor"
require "tempfile"
require "uuidtools"
require "htmlentities"
require_relative "../metanorma/context"
require "moxml"

# Nokogiri-parity helpers still called on Moxml nodes by the ported code.
module Moxml
  module Node
    # Nokogiri::XML::Node#xml? answers true only for the document node
    # (type == DOCUMENT_NODE); cleanup passes use it to stop parent walks.
    def xml?
      document?
    end

    def unlink
      remove
    end

    def first_element_child
      children.select(&:element?).first
    end

    def last_element_child
      children.select(&:element?).last
    end
  end

  module Document
    def reqt_iter(&block)
      xpath("//xmlns:requirement | //xmlns:recommendation | //xmlns:permission")
        .each_with_object({}, &block)
    end

    # Nokogiri's Document inherits Node#[]; a document node has no
    # attributes, so attribute lookup on it answers nil.
    def [](_name)
      nil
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

    class << self
      def attr_code(attributes)
        attributes.compact.transform_values do |v|
          v.is_a?(String) ? HTML_ENTITIES.decode(v) : v
        end
      end

      # Build an XML fragment from a Nokogiri-Builder-style block through
      # the Moxml fragment builder (lutaml/moxml#584): sibling top-level
      # nodes serialized as standalone markup, no root, no declaration.
      def noko_fragment(&block)
        builder = Moxml.fragment
        builder.build(&block)
        builder.to_xml(expand_empty: false)
      end

      # block for processing XML document fragments as XHTML,
      # to allow for HTMLentities
      # Unescape special chars used in Asciidoctor substitution processing
      def noko(_script = "Latn", &block)
        noko_fragment(&block)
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
        noko_fragment(&block).lines.map do |l|
          l.gsub(/\s*\n/, "")
        end
      end

      # Nokogiri parsed XML and fragments in recover mode: malformed input
      # (a bare "&", an unbound namespace prefix, stray control characters)
      # produced a best-effort tree instead of raising. Document text and
      # markup built during conversion still carry such fragments, so the
      # parses that replaced Nokogiri opt into the same recovery on a
      # context owned by the current Ractor.
      def recovering_moxml_context
        Metanorma::Context.current.fetch(:metanorma_recovering_moxml_context) do
          Moxml.new { |config| config.strict_parsing = false }
        end
      end

      def parse_xml_recovering(xml)
        recovering_moxml_context.parse(xml)
      end

      def parse_fragment_recovering(xml)
        Moxml::DocumentFragment.parse(xml, recovering_moxml_context)
      end

      def to_xhtml_fragment(xml)
        parse_fragment_recovering(xml)
      end

      # Character data an XML fragment parse returns as one text node
      # holding it unchanged. "<" and "&" begin markup and entity
      # references (a stray "&" is dropped), a carriage return becomes a
      # line feed, "]]>" is not character data, and the C0 controls other
      # than tab and line feed -- with U+FFFE and U+FFFF -- are dropped.
      FRAGMENT_PARSED_AWAY =
        /[<&\r]|\]\]>|[\x00-\x08\x0B\x0C\x0E-\x1F\u{FFFE}\u{FFFF}]/

      def fragment_verbatim_text?(text)
        text.is_a?(String) && text.encoding == Encoding::UTF_8 &&
          text.valid_encoding? && !text.match?(FRAGMENT_PARSED_AWAY)
      end

      # The same few XPaths are rewritten millions of times in one build, so
      # keep each result. Bounded, because some XPaths embed ids.
      NS_CACHE_LIMIT = 10_000

      def ns(xpath)
        cache = Metanorma::Context.current.fetch(:metanorma_ns_cache) { {} }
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
        x = Moxml.parse("<root>#{xml}</root>")
        x.traverse do |e|
          e.text? or next
          e.replace(e.text.public_send(kase))
        end
        x.root.children.to_xml
      end
    end
  end
end
