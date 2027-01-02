require_relative "../../utils"
require "base64"
require "securerandom"
require "fileutils"
require "pathname"
require "tempfile"

module Metanorma
  module Presentation
  module PresentationFunction
    # Helpers shared by the presentation XML converter, the Xref host it
    # hands to Metanorma::Presentation::Xref, and the HTML fragment renderer. They were
    # split out of the retired Metanorma::Presentation::Function::Utils mixin so that the
    # presentation stage no longer depends on the legacy HTML mixins.
    module Utils
      Hash.include Metanorma::Utils::Hash
      Array.include Metanorma::Utils::Array

      def to_xml(node)
        self.class.to_xml(node)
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

      # Character data an XML fragment parse returns as one text node
      # holding it unchanged. "<" and "&" begin markup and entity
      # references (a stray "&" is dropped), a carriage return becomes a
      # line feed, "]]>" is not character data, and the C0 controls other
      # than tab and line feed -- with U+FFFE and U+FFFF -- are dropped.
      FRAGMENT_PARSED_AWAY =
        /[<&\r]|\]\]>|[\x00-\x08\x0B\x0C\x0E-\x1F\u{FFFE}\u{FFFF}]/

      # Calls a reused Moxml context serves before it is retired and a
      # fresh one minted. A Moxml context can retain every wrapper minted
      # against it for its lifetime (strong table on some rubies), so it
      # is refreshed like the noko template (metanorma/metanorma#748).
      TEXT_NODE_XML_CALLS = 256

      # All <fetched> elements come from the parsed source document; the
      # presentation passes do not add any. Check the document once, then
      # let contenthash skip the per-element descendant scan when none exist.
      def presentation_contenthash(elem)
        doc = elem.document
        unless @presentation_contenthash_doc.equal?(doc)
          @presentation_contenthash_doc = doc
          @presentation_has_fetched = !doc.at("//*[local-name()='fetched']").nil?
        end
        Metanorma::Utils.contenthash(elem, fetched: @presentation_has_fetched)
      end

      # Descendant elements by name, looked up by direct traversal. The
      # native XPath engine rebuilds its element index after any node
      # creation or structural edit, and the presentation passes insert or
      # duplicate nodes before these lookups run per element; traversal
      # never touches the index.
      def descendant_elements(node, names)
        names = Array(names)
        out = []
        each_descendant_element(node) do |n|
          out << n if names.include?(n.name)
        end
        out
      end

      def first_descendant_element(node, name)
        each_descendant_element(node) do |n|
          return n if n.name == name
        end
        nil
      end

      def each_descendant_element(node, &block)
        case node
        when Array, ::Moxml::NodeSet
          node.each { |n| each_descendant_element(n, &block) }
        else
          stack = []
          push_child_elements_reversed(stack, node)
          until stack.empty?
            n = stack.pop
            yield n
            push_child_elements_reversed(stack, n)
          end
        end
      end

      def push_child_elements_reversed(stack, node)
        children = node.elements
        i = children.size
        while i.positive?
          i -= 1
          stack << children[i]
        end
      end

      def each_descendant(node, &block)
        case node
        when Array, ::Moxml::NodeSet
          node.each { |n| each_descendant(n, &block) }
        else
          node.each_node(&block)
        end
      end

      # Direct child lookups by name. A one-step child XPath still pays the
      # native XPath compile/context dispatch on every call, and the
      # caption conversion runs these lookups several times per block.
      def child_element(node, name)
        node.elements.find { |c| c.name == name }
      end

      def child_elements(node, name)
        names = Array(name)
        node.elements.select { |c| names.include?(c.name) }
      end

      def first_child_element(node, name)
        names = Array(name)
        node.elements.find { |c| names.include?(c.name) }
      end

      # Is +text+ character data that an XML fragment parse returns as one
      # text node holding +text+ unchanged? Only such text can skip the
      # parser: anything else comes out of it different from what went in.
      def fragment_verbatim_text?(text)
        text.is_a?(String) && text.encoding == Encoding::UTF_8 &&
          text.valid_encoding? && !text.match?(FRAGMENT_PARSED_AWAY)
      end

      # +text+ serialised as the one text node a fragment parse of it
      # would hold, without a parse (metanorma/metanorma#1542: these
      # fragments are built per label and per document identifier). The
      # node is minted through Moxml and serialised with the options the
      # parser path used, so the bytes are identical. A document/context
      # retains the nodes built against it (metanorma/metanorma#748), so
      # the document is per call, the context is renewed periodically,
      # and the nodes are dropped the moment they are serialised.
      XML_TEXT_ESCAPES = {
        "&" => "&amp;", "<" => "&lt;", ">" => "&gt;"
      }.freeze
      private_constant :XML_TEXT_ESCAPES

      def text_node_xml(text)
        text = text.to_s
        return text if text.empty?
        unless text.include?("&") || text.include?("<") || text.include?(">")
          return text
        end

        # A text node serialises with only &, < and > escaped; building a
        # document and node per label was most of the section naming cost.
        text.gsub(/[&<>]/, XML_TEXT_ESCAPES)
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

      NOTE_CONTAINER_NAMES = %w[annex foreword appendix introduction terms
                                acknowledgements executivesummary term clause
                                references figure formula table example
                                bibitem].map(&:freeze).freeze

      # The nearest container ancestor's id (the node itself qualifies when
      # it has children). A parent walk: the ancestor-axis XPath is routed
      # to the Ruby XPath engine and runs once per cross-reference.
      def get_note_container_id(node, type)
        names = NOTE_CONTAINER_NAMES
        names -= [type] if %w[figure table example].include?(type)
        current = node
        while current.is_a?(Moxml::Element)
          if names.include?(current.name) && current["id"] &&
              (!current.equal?(node) || !current.children.empty?)
            return current["id"]
          end
          current = current.parent
        end
        nil
      end

      # An element rename leaves the native XPath element index describing
      # the old name; Moxml routes every query to the Ruby XPath engine
      # until a structural edit rebuilds it. A pass that ends on a rename
      # (annex variant titles, floating titles, eref-to-xref conversion)
      # refreshes the index with a spliced-and-removed marker node so the
      # following passes stay on the native engine.
      def refresh_xpath_index(docxml)
        root = docxml.root or return
        root.add_child("<x/>").remove
      end

      def ancestor_with_attribute?(node, name, value)
        current = node.parent
        while current.is_a?(Moxml::Element)
          return true if current[name] == value

          current = current.parent
        end
        false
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

      # Characters HTMLEntities encodes in :hexadecimal mode; text with none
      # of them (all XML output of the presentation stage escapes them
      # already) round-trips through decode/encode unchanged.
      CLEANUP_ENTITIES_SPECIAL = /[\x00-\x1f\x7f&"'<>]/.freeze
      private_constant :CLEANUP_ENTITIES_SPECIAL

      def cleanup_entities(text, is_xml: true)
        if text.is_a?(String) && text.ascii_only? &&
            !CLEANUP_ENTITIES_SPECIAL.match?(text)
          return text
        end

        c = html_entities
        if is_xml
          text.split(/([<>])/).each_slice(4).map do |a|
            a[0] = c.encode(c.decode(a[0]), :hexadecimal)
            a
          end.join
        else c.encode(c.decode(text), :hexadecimal)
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

      def save_dataimage(uri, _relative_dir = true)
        %r{^data:(?<imgclass>image|application)/(?<imgtype>[^;]+);(?:charset=[^;]+;)?base64,(?<imgdata>.+)$} =~ uri
        imgtype = "emf" if emf?("#{imgclass}/#{imgtype}")
        imgtype = imgtype.sub(/\+[a-z0-9]+$/, "") # svg+xml
        imgtype = "png" unless /^[a-z0-9]+$/.match? imgtype
        imgtype == "postscript" and imgtype = "eps"
        Tempfile.open(["image", ".#{imgtype}"],
                      mode: File::BINARY | File::SHARE_DELETE) do |f|
          f.binmode
          f.write(Base64.strict_decode64(imgdata))
          @tempfile_cache << f # persist to the end
          f.path
        end
      end

      def emf?(type)
        %w(application/emf application/x-emf image/x-emf image/x-mgx-emf
           application/x-msmetafile image/x-xbitmap image/emf).include? type
      end

      def eps?(type)
        %w(application/postscript image/x-eps).include? type
      end

      def imgfile_suffix(uri, suffix)
        "#{File.join(File.dirname(uri), File.basename(uri, '.*'))}.#{suffix}"
      end

      def i18n_delim(type, default)
        @i18n&.get&.dig("#{type}_delimiter") ||
          @i18n&.get&.dig("caption_delimiter") || default
      end

      def clausedelim
        i18n_delim("clause", ".")
      end

      def single_term_clause?(elem)
        t = elem.xpath(ns("./clause | ./terms | ./definitions | ./references"))
        t.size == 1 && %w(terms definitions references).include?(t[0].name)
      end

      def norm_ref_xpath
        "//bibliography/references[@normative = 'true'] | " \
          "//bibliography/clause[.//references[@normative = 'true']] | " \
          "//sections/references[@normative = 'true'] | " \
          "//sections/clause[not(@type)][.//references[@normative = 'true']]"
      end

      def bibliography_xpath
        "//bibliography/clause[.//references]" \
          "[not(.//references[@normative = 'true'])] | " \
          "//bibliography/references[@normative = 'false']"
      end

      def init_file(filename, file, debug)
        filepath = Pathname.new(filename)
        filename = filepath.sub_ext("").sub(/\.presentation$/, "").to_s
        init_workdirs(file, debug)
        dir = init_dir(debug)
        @filename = filename
        @output_dir = File.dirname(filename)
        @localdir = "#{@baseassetpath || filepath.parent.to_s}/"
        @sourcedir = @localdir
        @sourcefilename and
          @sourcedir = "#{Pathname.new(@sourcefilename).parent}/"
        [filename, dir]
      end

      # The work root hosts the compile's shared asset store and this
      # converter's scratch directory. It is supplied by the compile
      # driver (Metanorma::Compile), which derives it from the source
      # content and owns its teardown. Standalone converters use isolated
      # roots so overlapping conversions cannot remove each other's files.
      def init_workdirs(_file, debug)
        @workdir ||= File.join(
          Dir.tmpdir, "isodoc-work",
          "doc-#{SecureRandom.hex(16)}"
        )
        unless debug
          @asset_store = AssetStore.new(File.join(@workdir, "assets"))
        end
      end

      # Per-converter scratch under the work root, keyed by the converter
      # class so parallel output legs never share scratch state.
      def init_dir(debug)
        dir = File.join(leg_workdir, "files")
        unless debug
          FileUtils.mkdir_p(dir)
          FileUtils.chmod 0o777, dir
          FileUtils.rm_rf "#{dir}/*"
        end
        dir
      end

      # This converter's leg directory under the work root: hosts its
      # scratch and its transient intermediate artifacts. Removed with the
      # work root, whose teardown belongs to the compile driver (or to
      # this converter, when it derived the root itself).
      def leg_workdir
        File.join(@workdir, converter_work_name)
      end

      def converter_work_name
        self.class.name.split("::").last
          .gsub(/(.)([A-Z])/) { "#{Regexp.last_match(1)}_#{Regexp.last_match(2)}" }
          .downcase
      end

      # The asset store of the compile. Images are ingested here exactly
      # once, under their content address; emitted output resolves them
      # through rel_asset_path.
      def asset_store
        @asset_store
      end

      # The sections the metadata shell omits: every @meta.* lookup runs
      # against the header, so a value that lives in the body is read in
      # the flavor's info override, which receives the full document.
      INFO_EXCLUDED_SECTIONS = %w[
        preface sections annex bibliography colophon indexsect
        fmt-footnote-container
      ].freeze

      # The metadata pass: @meta.* see the header-only shell, so the
      # descendant //bibdata and //metanorma-extension lookups do not walk
      # the body. A flavor's override reads body-derived values from the
      # full isoxml before calling super.
      def info(isoxml, out)
        meta_xml = metadata_only_xml(isoxml)
        @meta.localdir = @localdir
        @meta.presentation meta_xml, out
        @meta.bibdata meta_xml, out
        @meta.title meta_xml, out
        @meta.subtitle meta_xml, out
        @meta.docstatus meta_xml, out
        @meta.docid meta_xml, out
        @meta.otherid meta_xml, out
        @meta.docnumeric meta_xml, out
        @meta.doctype meta_xml, out
        @meta.author meta_xml, out
        @meta.bibdate meta_xml, out
        @meta.relations meta_xml, out
        @meta.version meta_xml, out
        @meta.url meta_xml, out
        @meta.keywords meta_xml, out
        @meta.note meta_xml, out
        @meta.images meta_xml, out
        @meta.get
      end

      private

      # Build a lightweight header-only Moxml document for @meta lookups so
      # descendant //bibdata/... and //metanorma-extension/... XPaths do not
      # walk the entire document body 100+ times per compile.
      def metadata_only_xml(isoxml)
        return isoxml unless isoxml.is_a?(Moxml::Document) && isoxml.root

        root = isoxml.root
        has_body = root.children.any? do |el|
          el.element? && INFO_EXCLUDED_SECTIONS.include?(el.name)
        end
        return isoxml unless has_body

        shell = isoxml.context.create_document
        new_root = shell.create_element(root.name)
        root.namespace_definitions.each do |ns_def|
          new_root.add_namespace_definition(ns_def.prefix, ns_def.href)
        end
        root.attribute_nodes.each { |attr| new_root[attr.name] = attr.value }
        shell.root = new_root
        # Build the header children directly in the shell document by
        # parsing their serialized form into it. Adding another
        # document's nodes (el.dup) makes the adapter adopt and absorb
        # the full source document: its pool moves to the shell, and
        # the cross-document pin attachments keep both native documents
        # alive for as long as the strong native attachment registry
        # holds their IDs (a process-long leak of the whole document).
        ns_decls = root.namespace_definitions.map do |ns_def|
          prefix = ns_def.prefix
          key = prefix && !prefix.empty? ? "xmlns:#{prefix}" : "xmlns"
          %( #{key}="#{Moxml::XmlEmitter.escape_attribute(ns_def.href.to_s)}")
        end.join
        header_xml = root.children.filter_map do |el|
          next unless el.element?
          next if INFO_EXCLUDED_SECTIONS.include?(el.name)

          el.to_xml
        end.join
        fragment = isoxml.context.parse_fragment(
          "<wrap#{ns_decls}>#{header_xml}</wrap>", host: shell.native
        )
        fragment.first&.children&.each { |el| new_root.add_child(el) }
        shell.root.default_namespace = root.namespace.href if root.namespace
        shell
      end
    end
  end
end
end
