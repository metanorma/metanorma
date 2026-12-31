require "date"
require "moxml"
require "htmlentities"
require "pathname"
require_relative "../../isodoc"
require "relaton"
require "fileutils"
require_relative "../../metanorma/utils"
require_relative "../semantic_bibdata"
require_relative "render"
require_relative "localbib"
require_relative "init"
require_relative "../../mn-requirements"

module Asciidoctor
  module Compliance
    ADMONITION_STYLES.add("EDITOR") unless ADMONITION_STYLES.include?("EDITOR")
  end
end

module Metanorma
  module Standoc
    module Base
      FONTS_MANIFEST = "fonts-manifest".freeze

      attr_accessor :log

      def xml_root_tag
        "metanorma"
      end

      def xml_namespace
        "https://www.metanorma.org/ns/standoc"
      end

      def document(node)
        ret = document1(node)
        clean_exit
        ret
      # A caller-supplied log (Metanorma::Compile) records the re-raised
      # exception itself, as a :parse Diagnostic with its cause chain; a
      # converter run on its own records it here.
      rescue StandardError => e
        @local_log and @log.add("STANDOC_50", nil, params: [e.message])
        clean_exit
        raise e
      end

      def document1(node)
        init(node)
        doc = makexml(node)
        ret = to_xml(doc)
        capture_semantic_bibdata(node, doc)
        release_lutaml_caches
        outputs(node, ret) unless node.attr("nodoc") || !node.attr("docfile")
        ret
      end

      # Hand the compile the bibdata node, re-rooted out of the semantic
      # DOM alive here, so the compile does not parse the semantic XML
      # again to find it (metanorma#2150). Optional: without a sink in
      # the Asciidoctor options this does nothing, and the compile falls
      # back to parsing the semantic XML.
      def capture_semantic_bibdata(node, doc)
        sink = node.options[Metanorma::SemanticBibdata::SINK_OPTION] or return
        sink[Metanorma::SemanticBibdata::SINK_KEY] =
          Metanorma::SemanticBibdata.from_document(doc)
      rescue StandardError
        # A subtree that cannot stand as its own document leaves the
        # sink empty: the compile's parse fallback owns the result.
        nil
      end

      # In-place bang passes: the three sequential whole-document
      # substitutions each allocate a full copy of the document string
      # when written with non-bang gsub; on large compiles this phase
      # was a top transient-allocation site. Sequential semantics are
      # preserved exactly (the sourcecode/name collapse relies on the
      # newlines the first two passes insert).
      CLOSE_TAG = %r{(</(clause|table|figure|p|bibitem|ul|ol|dl|dt|dd|li|example|
            sourcecode|formula|quote|references|annex|appendix|title|name|note|
            thead|tbody|tfoot|th|td|form|requirement|recommendation|permission|
            imagemap|svgmap|preferred|admitted|related|domain|deprecates|
            letter-symbol|graphical-symbol|expression|subject|abbreviation-type|
            pronunciation|grammar|term|terms|termnote|termexample|source|
            origin|termref|modification)>)}x.freeze
      OPEN_TITLE_NAME = %r{(<(title|name))}.freeze
      SOURCECODE_NAME = %r{(<sourcecode[^<>]*+>)\s++(<name[^<>]*+>(?>.*?</name>))\s++}m.freeze

      # The lutaml plugin's macro caches hold fully parsed multi-GB XMI
      # trees that serve only macro rendering during conversion; release
      # them before the output phases stack their own document DOMs.
      def release_lutaml_caches
        return unless defined?(Metanorma::Plugin::Lutaml::CacheRegistry)

        Metanorma::Plugin::Lutaml::CacheRegistry.clear_all
      end

      def insert_xml_cr(doc)
        doc.gsub!(CLOSE_TAG, "\\1\n")
        doc.gsub!(OPEN_TITLE_NAME, "\n\\1")
        doc.gsub!(SOURCECODE_NAME, "\\1\\2")
        doc
      end

      def version
        flavour = self.class.name.sub(/::Converter$/, "").sub(/^.+::/, "")
        Metanorma.const_get(flavour)::VERSION
      end

      def schema_version
        f = File.read(File.join(File.dirname(__FILE__), "..", "validate",
                                "standoc.rng"))
        m = / VERSION (v\S+)/.match(f)
        m[1]
      end

      # A log passed in by the caller (Metanorma::Compile) is reported by
      # the caller; a converter run on its own reports its own log.
      def clean_exit
        !@novalid && @local_log and
          @log.write_diagnostics("#{@output_dir}#{@filename}")
        @files_to_delete.each { |f| FileUtils.rm f }
      end

      def clean_abort(msg, file = nil)
        if file
          doc = to_xml(file)
          File.open("#{@filename}.xml.abort", "w:UTF-8") { |f| f.write(doc) }
        end
        clean_exit
        abort(msg)
      end

      def makexml1(node)
        result = [<<~XML,
          <?xml version='1.0' encoding='UTF-8'?>
          <#{xml_root_tag} type='semantic' version='#{version}' schema-version='#{schema_version}' flavor='#{processor.new.asciidoctor_backend}'>
        XML
                  noko { |ixml| front node, ixml },
                  semantic_body(node),
                  "</#{xml_root_tag}>"]
        Metanorma::Utils::GcBudget.gc_when_bloated!
        insert_xml_cr(textcleanup(result)).tap do
          # The assembly passes build three whole-document string
          # copies; collect before the cleanup parse so the budget
          # reflects post-assembly, not mid-string, pressure.
          Metanorma::Utils::GcBudget.gc_when_bloated!
        end
      end

      def semantic_body(node)
        if sectioned_semantic?(node)
          @sectioned_semantic = true
          middle_sectioned(node)
        else
          noko { |ixml| middle node, ixml }
        end
      end

      def makexml(node)
        result = makexml1(node)
        ret1 = cleanup(result)
        Metanorma::Utils::GcBudget.gc_when_bloated!
        unless @novalid || in_isolated_conversion?
          validate_processor = validate_class.new(self)
          validate_processor.validate(ret1)
          Metanorma::Utils::GcBudget.gc_when_bloated!
          @files_to_delete = validate_processor.files_to_delete
        end
        # Content checks address the unqualified tree the cleanup passes
        # produce, so the namespace is declared after validation. Flavour
        # validators that override #validate without the Standoc base
        # (ISO, GB) leave the tree unqualified: declaring it here makes
        # the namespace the converter's contract on every path.
        declare_document_namespace(ret1)
        ret1
      end

      def declare_document_namespace(doc)
        return if @nocleanup
        return if doc.root.nil? || doc.root.namespace&.href == xml_namespace

        doc.root.add_namespace(nil, xml_namespace)
      end

      def validate_class
        Object.const_get(
          self.class.name.sub(/::Converter$/, "::Validate"),
        )
      end

      def moxml_context
        @moxml_context ||= Moxml.new(:leptris)
      end

      def cleanup(result)
        # Pass-through markup can carry fragments Nokogiri recovered from
        # (e.g. a namespace prefix declared on a descendant); keep that
        # recovery contract on the generated document.
        ret1 = moxml_context.parse(result, strict: false)
        @nocleanup and return ret1
        cleanup_processor = cleanup_class.new(self)
        ret1 = cleanup_processor.cleanup(ret1)
        @log = cleanup_processor.log # Sync log back from cleanup
        @files_to_delete = cleanup_processor.files_to_delete
        ret1
      end

      def cleanup_class
        Object.const_get(
          self.class.name.sub(/::Converter$/, "::Cleanup"),
        )
      end

      def in_isolated_conversion?
        !@isolated_conversion_stack.empty?
      end

      def semantic_headless?
        @semantic_headless
      end

      def draft?
        @draft
      end

      def doctype(node)
        ret = node.attr("doctype")&.gsub(/\s+/, "-")&.downcase ||
          @default_doctype
        ret = @default_doctype if ret == "article"
        ret
      end

      def front(node, xml)
        xml.bibdata **attr_code(type: "standard") do |b|
          metadata node, b
        end
      end

      def middle(node, xml)
        xml.sections do |s|
          s << node.content if node.blocks?
        end
      end

      # `:sectioned-semantic:` assembles <sections> through the leptris
      # engine (moxml) instead of the classic whole-document Nokogiri
      # fragment; falls back when middle() is overridden by a flavor
      def sectioned_semantic?(node)
        !node.attr("sectioned-semantic").nil? &&
          method(:middle).owner == Metanorma::Standoc::Base
      end

      # node.content is already fully serialized per section; a single
      # parse into a lean leptris DOM replaces the classic
      # parse+serialize round trip. The doc wrapper is held while
      # serializing: it owns the native tree via a GC finalizer.
      def middle_sectioned(node)
        return "<sections/>" unless node.blocks?

        context = Moxml.new(:leptris)
        doc = context.parse("<sections>#{node.content}</sections>")
        doc.root.to_xml(indent: 0)
      end

      def metadata_attrs(node)
        out = node.attributes.each_with_object([]) do |(k, v), ret|
          %w(presentation semantic).each do |t|
            /^#{t}-metadata-/.match?(k) or next
            k = k.sub(/^#{t}-metadata-/, "")
            csv_split(v.gsub("&amp;#", "&#"), ",", encode: false)&.each do |c|
              ret << "<#{t}-metadata><#{k}>#{c}</#{k}></#{t}-metadata>"
            end
          end
        end.join
        out + document_scheme_metadata(node) + index_metadata(node) +
          output_extensions_metadata(node)
      end

      def document_scheme_metadata(node)
        a = document_scheme(node) or return ""
        "<presentation-metadata><document-scheme>" \
          "#{a}</document-scheme></presentation-metadata>"
      end

      # opt out of index case folding: identifier-heavy documents, where
      # Activity and activity are distinct case-bearing names
      # (metanorma/metanorma#298)
      def index_metadata(node)
        a = node.attr("index-case-sensitive")
        a.nil? || a == "false" and return ""
        "<presentation-metadata><index-case-sensitive>" \
          "true</index-case-sensitive></presentation-metadata>"
      end

      # persist the requested output formats, so that a later compile of
      # the semantic XML honours them (metanorma/metanorma-cli#155)
      def output_extensions_metadata(node)
        a = node.attr("mn-output-extensions") or return ""
        a = a.split(",").map(&:strip).reject(&:empty?).join(",")
        a.empty? and return ""
        "<presentation-metadata><output-extensions>" \
          "#{a}</output-extensions></presentation-metadata>"
      end

      def document_scheme(node)
        node.attr("document-scheme")
      end

      private

      def outputdir(node)
        if node.attr("output_dir").nil_or_empty?
          Metanorma::Utils::localdir(node)
        else File.join(node.attr("output_dir"), "")
        end
      end
    end
  end
end
