require_relative "../../metanorma/utils"
require_relative "utils_img"

module IsoDoc
  module Function
    module Utils
      Hash.include Metanorma::Utils::Hash
      Array.include Metanorma::Utils::Array

      def to_xml(node)
        self.class.to_xml(node)
      end

      def date_range(date)
        self.class.date_range(date)
      end

      def ns(xpath)
        self.class.ns(xpath)
      end

      def start_of_sentence(node)
        self.class.start_of_sentence(node)
      end

      def insert_tab(out, count)
        tab = %w(Hans Hant Jpan Kore).include?(@script) ? "&#x3000;" : "&#xa0; "
        [1..count].each { out << tab }
      end

      def noko(&)
        Metanorma::Utils::noko_html(&)
      end

      # Calls a reused Moxml context serves before it is retired and a
      # fresh one minted. A Moxml context can retain every wrapper minted
      # against it for its lifetime (strong table on some rubies), so it
      # is refreshed like the noko template (metanorma/metanorma#748).
      TEXT_NODE_XML_CALLS = 256

      # Is +text+ character data that an XML fragment parse returns as one
      # text node holding +text+ unchanged? Only such text can skip the
      # parser: anything else comes out of it different from what went in.
      def fragment_verbatim_text?(text)
        Metanorma::Utils.fragment_verbatim_text?(text)
      end

      def parse_xml_recovering(xml)
        Metanorma::Utils.parse_xml_recovering(xml)
      end

      def parse_fragment_recovering(xml)
        Metanorma::Utils.parse_fragment_recovering(xml)
      end

      # +text+ serialised as the one text node a fragment parse of it
      # would hold, without a parse (metanorma/metanorma#1542: these
      # fragments are built per label and per document identifier). The
      # node is minted through Moxml and serialised with the options the
      # parser path used, so the bytes are identical. A document/context
      # retains the nodes built against it (metanorma/metanorma#748), so
      # the document is per call, the context is renewed periodically,
      # and the nodes are dropped the moment they are serialised.
      def text_node_xml(text)
        # Verbatim character data serialises to itself, with one exception:
        # the text-node serializer escapes ">" as "&gt;". Returning the
        # string directly skips minting a Moxml document and text node for
        # every label and identifier (thousands per presentation build).
        text.is_a?(String) && fragment_verbatim_text?(text) &&
          !text.include?(">") and return text

        calls = @text_node_xml_calls = @text_node_xml_calls.to_i + 1
        if @text_node_xml_context.nil? || calls > TEXT_NODE_XML_CALLS
          @text_node_xml_context = Moxml.new
          @text_node_xml_calls = 1
        end
        @text_node_xml_context.create_document.create_text(text)
          .to_xml(encoding: "UTF-8", indent: 0)
      end

      # Entity-decode attribute values. Values without "&" cannot carry an
      # entity, so they are returned as they are: this runs once per table
      # cell and paragraph, and the decoder plus a new Hash per call were a
      # measurable share of math-heavy documents' HTML build.
      def attr_code(attributes)
        ret = attributes.compact
        return ret unless ret.values.any? { |v| v.is_a?(String) && v.include?("&") }

        ret.transform_values! do |v|
          v.is_a?(String) && v.include?("&") ? html_entities.decode(v) : v
        end
      end

      def html_entities
        @c || (@html_entities_decoder ||= HTMLEntities.new)
      end

      # metanorma/metanorma-standoc#1197: render an author's custom @class
      # additively, augmenting a block's built-in HTML class rather than
      # replacing it. `base` is the block's hardcoded class ("figure",
      # "Sourcecode", ...) or nil for blocks with no built-in class; the author
      # class (if any) is appended. Returns nil when the result is empty, so a
      # class-less block does not gain an empty class attribute.
      def merge_html_class(base, node)
        ret = [base, node["class"]].compact.join(" ")
        ret.empty? ? nil : ret
      end

      DOCTYPE_HDR = "<!DOCTYPE html SYSTEM " \
                    '"http://www.w3.org/TR/xhtml1/DTD/xhtml1-strict.dtd">'.freeze

      def to_xhtml(xml)
        xml = to_xhtml_prep(xml)
        begin
          Moxml.parse(xml, strict: true)
        rescue Moxml::ParseError => e
          File.open("#{@filename}.#{@format}.err", "w:UTF-8") do |f|
            f.write xml
          end
          abort "Malformed Output XML for #{@format}: #{e} " \
                "(see #{@filename}.#{@format}.err)"
        end
      end

      def numeric_escapes(xml)
        Metanorma::Utils::numeric_escapes(xml)
      end

      def to_xhtml_prep(xml)
        xml.gsub!(/\A<\?xml[^<>]*>\n?/, "")
        xml.include?("<!DOCTYPE ") || (xml = DOCTYPE_HDR + xml)
        numeric_escapes(xml)
      end

      def to_xhtml_fragment(xml)
        Metanorma::Utils::to_xhtml_fragment(xml)
      end

      def from_xhtml(xml)
        numeric_escapes(to_xml(xml)
          .sub(%r{ xmlns="http://www.w3.org/1999/xhtml"}, ""))
      end

      CLAUSE_ANCESTOR = <<~XPATH.strip.freeze
        .//ancestor::*[local-name() = 'annex' or local-name() = 'definitions' or local-name() = 'executivesummary' or local-name() = 'acknowledgements' or local-name() = 'term' or local-name() = 'appendix' or local-name() = 'foreword' or local-name() = 'introduction' or local-name() = 'terms' or local-name() = 'clause' or local-name() = 'references']/@id
      XPATH

      CLAUSE_ANCESTOR_NAMES = %w[annex definitions executivesummary
                                 acknowledgements term appendix foreword
                                 introduction terms clause references]
                                   .map(&:freeze).freeze

      # The nearest clause-like ancestor carrying an id. This is asked once
      # per numbered asset, on every xref pass; an ancestor walk answers it
      # directly, where the equivalent axis query re-scanned each descendant
      # of the node (tens of seconds per pass on table-heavy documents).
      # The node itself qualifies while it has children, since that is how
      # the axis query reached it.
      def get_clause_id(node)
        if CLAUSE_ANCESTOR_NAMES.include?(node.name) && node["id"] &&
            !node.children.empty?
          return node["id"]
        end

        nearest_clause_ancestor_id(node)
      end

      def nearest_clause_ancestor_id(node)
        ancestor = node.ancestors.find do |a|
          CLAUSE_ANCESTOR_NAMES.include?(a.name) && a["id"]
        end
        ancestor && ancestor["id"]
      end

      NOTE_CONTAINER_ANCESTOR = <<~XPATH.strip.freeze
        .//ancestor::*[local-name() = 'annex' or local-name() = 'foreword' or local-name() = 'appendix' or local-name() = 'introduction' or local-name() = 'terms' or local-name() = 'acknowledgements' or local-name() = 'executivesummary' or local-name() = 'term' or local-name() = 'clause' or local-name() = 'references' or local-name() = 'figure' or local-name() = 'formula' or local-name() = 'table' or local-name() = 'example' or local-name() = 'bibitem']/@id
      XPATH

      # no recursion on references
      def get_note_container_id(node, type)
        xpath = NOTE_CONTAINER_ANCESTOR.dup
        %w(figure table example).include?(type) and
          xpath.sub!(%r[ or local-name\(\) = '#{type}'], "")
        container = node.xpath(xpath)
        container&.last&.text || nil
      end

      def sentence_join(array)
        array.nil? || array.empty? and return ""
        if array.length == 1 then array[0]
        else
          @i18n.l10n("#{array[0..-2].join(', ')} #{@i18n.and} #{array.last}",
                     @lang, @script)
        end
      end

      # avoid `; avoid {{ (Liquid Templates); avoid [[ (Javascript)
      def extract_delims(text)
        @openmathdelim = "(#("
        @closemathdelim = ")#)"
        while text.include?(@openmathdelim) || text.include?(@closemathdelim)
          @openmathdelim += "("
          @closemathdelim += ")"
        end
        [@openmathdelim, @closemathdelim]
      end

      def header_strip(hdr)
        # \s[^<>]* rather than \s[^<>]+: \s already guarantees one whitespace
        # char after <p, so [^<>]* (zero or more) suffices for any attributes,
        # and removes the polynomial interaction between \s and [^<>]+.
        h1 = to_xhtml_fragment(hdr.to_s.gsub(%r{<br\s*/>}, " ")
          .gsub(%r{</?p(\s[^<>]*)?>}, "")
          .gsub(/<\/?h[123456][^<>]*>/, "").dup)
        h1.traverse do |x|
          if x.name == "span" && x["style"]&.include?("mso-tab-count")
            x.replace(" ")
          elsif header_strip_elem?(x) then x.remove
          elsif x.name == "a" then x.replace(x.children)
          end
        end
        from_xhtml(h1)
      end

      def header_strip_elem?(elem)
        elem.name == "img" ||
          (elem.name == "span" && elem["class"] == "MsoCommentReference") ||
          (elem.name == "a" && elem["class"] == "FootnoteRef") ||
          (elem.name == "span" && elem["style"]&.include?("mso-bookmark"))
      end

      def liquid(doc)
        # unescape HTML escapes in doc
        doc = doc.split(%r<(\{%|%\})>).each_slice(4).map do |a|
          a[2] = a[2].gsub("&lt;", "<").gsub("&gt;", ">") if a.size > 2
          a.join
        end.join
        Liquid::Template.parse(doc)
      end

      def empty2nil(str)
        !str.nil? && str.is_a?(String) && str.empty? and return nil
        str
      end

      def populate_template(docxml, _format = nil)
        meta = @meta
          .get
          .merge(@labels ? { labels: @labels } : {})
          .merge(@meta.labels ? { labels: @meta.labels } : {})
          .merge(fonts_options || {})
        liquid(docxml).render(meta.stringify_all_keys
          .transform_values { |v| empty2nil(v) })
          .gsub("&lt;", "&#x3c;").gsub("&gt;", "&#x3e;").gsub("&amp;", "&#x26;")
      end

      LABELLED_ANCESTOR_ELEMENTS =
        %w(example requirement recommendation permission
           note table figure sourcecode).freeze

      def labelled_ancestor(elem, exceptions = [])
        !elem.ancestors.map(&:name)
          .intersection(LABELLED_ANCESTOR_ELEMENTS - exceptions).empty?
      end

      def cleanup_entities(text, is_xml: true)
        c = HTMLEntities.new
        if is_xml
          text.split(/([<>])/).each_slice(4).map do |a|
            a[0] = c.encode(c.decode(a[0]), :hexadecimal)
            a
          end.join
        else c.encode(c.decode(text), :hexadecimal)
        end
      end

      def external_path(path)
        win = !!((RUBY_PLATFORM =~ /(win|w)(32|64)$/) ||
                 (RUBY_PLATFORM =~ /mswin|mingw/))
        win or return path
        path.tr!(%{/}, "\\")
        path[/\s/] ? "\"#{path}\"" : path
      end

      # Unescape &#x26; to & in href attributes only
      # This ensures URLs work correctly while preserving &#x26; in text content
      # This operates on the final string output after all Nokogiri processing
      def unescape_amp_in_hrefs(html)
        # Match href="..." and href='...' separately
        # Note: populate_template converts &amp; to &#x26;, so we replace that
        html.gsub(/(href\s*=\s*")([^"]*)"|(href\s*=\s*')([^']*)'/) do
          if Regexp.last_match(1)
            "#{Regexp.last_match(1)}#{Regexp.last_match(2).gsub('&#x26;',
                                                                '&')}\""
          else
            "#{Regexp.last_match(3)}#{Regexp.last_match(4).gsub('&#x26;',
                                                                '&')}'"
          end
        end
      end

      # parse CSV-encoded key=value attribute
      COMMA_PLACEHOLDER = "##COMMA##".freeze

      # Temporarily replace commas inside quotes with a placeholder
      def comma_placeholder(options)
        processed = ""
        in_quotes = false
        options.each_char do |c|
          c == "'" and in_quotes = !in_quotes
          processed << if c == "," && in_quotes
                         COMMA_PLACEHOLDER
                       else c
                       end
        end
        processed
      end

      def quote_csv_attribute_keys(options)
        parts = options.split("='", -1)
        return options if parts.size == 1

        out = +""
        parts[0...-1].each do |part|
          start = part.length
          while start.positive?
            ch = part[start - 1]
            break unless (ch >= "a" && ch <= "z") || ch == "_"

            start -= 1
          end
          if start < part.length
            out << part[0...start] << "'" << part[start..] << "="
          else
            out << part << "='"
          end
        end
        out << parts[-1]
        options.replace(out)
      end

      def csv_attribute_extract(options)
        quote_csv_attribute_keys(options)
        processed = comma_placeholder(options)
        CSV.parse_line(processed, quote_char: "'")
          .each_with_object({}) do |x, acc|
          x.gsub!(COMMA_PLACEHOLDER, ",")
          m = /^(.+?)=(.*)?$/.match(x) or next
          acc[m[1].to_sym] = m[2].sub(/^(["'])(.+)\1$/, "\\2")
        end
      end
    end
  end
end
