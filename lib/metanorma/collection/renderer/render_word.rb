require "moxml"

module Metanorma
  class Collection
    class Renderer
      def docconv(added_options = {})
        @tempfile_cache ||= []
        flavor = Util::taste2flavor(@flavor).to_sym
        opts = Util::taste2isodoc_attrs(@flavor, :doc)
        x = Asciidoctor.load nil, backend: flavor
        x.converter.doc_converter(DocOptionsNode.new(@directives, @dirname,
                                                     added_options.merge(opts)))
      end

      def concat_extract_files(filename)
        xml = Moxml.parse(File.read(filename, encoding: "UTF-8"),
                          adapter: :nokogiri, strict: false).native
        docs = xml.xpath(ns("//doc-container")).each_with_object([]) do |x, m|
          n = Moxml.new(:nokogiri).create_document.native
          n.add_child(x.elements.first.remove)
          m << n
        end
        [wrapping_doc(docs.first.dup, xml), docs]
      end

      def wrapping_doc(doc, xml)
        doc.at(ns("//bibdata")).replace(xml.at(ns("//bibdata")).to_xml)
        sections = wrapping_doc_body(doc)
        wrapping_doc_intro_outro(xml, sections)
        set_displayorder_wrapping_doc(doc)
      end

      def wrapping_doc_intro_outro(xml, sections)
        p = xml.at(ns("//prefatory-content")) and
          sections.previous = "<preface>#{p.children.to_xml}</preface>"
        p = xml.at(ns("//final-content")) and
          sections.next = "<annex>#{p.children.to_xml}</annex>"
      end

      def wrapping_doc_body(doc)
        doc.xpath(ns("//annex | //preface | //bibliography")).each(&:remove)
        s = doc.at(ns("//sections")) ||
          doc.root.elements[-1].after("<sections/>").next
        repl = <<~BODY
          <sections><clause id='_collection_placeholder'><p>PLACEHOLDER</p></clause></sections>
        BODY
        s.replace(repl)
        doc.at(ns("//sections"))
      end

      def set_displayorder_wrapping_doc(doc)
        doc.xpath(ns("//preface/* | //sections/* | //annex"))
          .each_with_index do |x, i|
          x["displayorder"] = i + 1
        end
        doc
      end

      SECTION_BREAK =
        '<p class="MsoNormal"><br clear="all" class="section"/></p>'.freeze
      DIV1 = '<div class="WordSection1">&#xa0;</div>'.freeze
      DIV2 = '<div class="WordSection2">&#xa0;</div>'.freeze

      def docconv_convert1(docs)
        docs.each_with_index.with_object([]) do |(d, i), m|
          conv = docconv
          conv.convert_init(d.to_xml(encoding: "UTF-8"), "xxxx", false)
          html = conv.postprocess_cleanup(conv.convert1(d, "xxx", "."))
          @tempfile_cache += conv.tempfile_cache # hold on to the temp img files
          b = Moxml.parse(html, adapter: :nokogiri,
                                strict: false).native.at("//body")
          i == docs.size - 1 or
            b << '<p class="MsoNormal"><br clear="all" class="section"/></p>'
          m << b.children
        end
      end

      def collection_coverpages(conv, docs)
        conv.wordintropage and [DIV2, SECTION_BREAK].reverse_each do |s|
          docs.unshift(Moxml.parse(s, adapter: :nokogiri,
                                      strict: false).native.root)
        end
        conv.wordcoverpage and [DIV1, SECTION_BREAK].reverse_each do |s|
          docs.unshift(Moxml.parse(s, adapter: :nokogiri,
                                      strict: false).native.root)
        end
        docs
      end

      # The combined Word document is built by the legacy HTML Word pipeline;
      # a flavour that writes DOCX has none, and keeps one DOCX per document.
      def docconv_convert(filename)
        docconv.respond_to?(:convert1) or return warn_no_collection_word

        pref_file, docs = concat_extract_files(filename)
        body = docconv_convert1(docs)
        collection_conv = overall_docconv_converter(body)
        collection_coverpages(collection_conv, body)
        collection_conv.convert(filename, pref_file.to_xml, false)
      end

      def warn_no_collection_word
        ::Metanorma::Util.log(
          "[metanorma] Warning: no combined Word document is written for a " \
          "collection of this flavor; each document has its own DOCX.",
          :warning,
        )
      end

      def overall_docconv_cover(collection_conv)
        p = Util::hash_key_detect(@directives, "collection-word-coverpage", nil)
        collection_conv.wordcoverpage =
          Util::rel_path_resolve(@dirname, p)
        p = Util::hash_key_detect(@directives, "collection-word-intropage", nil)
        collection_conv.wordintropage =
          Util::rel_path_resolve(@dirname, p)
      end

      def overall_docconv_converter(body)
        collection_conv = docconv
        collection_conv.options[:collection_doc] = body.map(&:to_xml).join
        overall_docconv_cover(collection_conv)

        def collection_conv.postprocess_cleanup(result)
          ret = to_xhtml(super)
          b = ret.at("//div[@id = '_collection_placeholder']")
          b.replace(@options[:collection_doc])
          from_xhtml(ret)
        end

        collection_conv
      end

      class DocOptionsNode
        def initialize(directives, dir, options)
          @dir = dir
          @wordcoverpage =
            Util::hash_key_detect(directives, "document-word-coverpage",
                                  @wordcoverpage)
          @wordintropage =
            Util::hash_key_detect(directives, "document-word-intropage",
                                  @wordintropage)
          @options = options
        end

        def attr(key)
          case key
          when "wordcoverpage" then Util::rel_path_resolve(@dir, @wordcoverpage)
          when "wordintropage" then Util::rel_path_resolve(@dir, @wordintropage)
          else @options[key.to_sym]
          end
        end
      end
    end
  end
end
