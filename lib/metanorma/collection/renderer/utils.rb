require "marcel"
require "moxml"
# The renderer reaches FontistHelper without this gem's entry file; the
# namespace file is loaded here so the member is registered on this path.
require_relative "../../util"
require_relative "../../image"

module Metanorma
  class Collection
    class Renderer
      # HTML fragment construction through the Moxml facade. The
      # parse_html entry point gives the engine's HTML serializer, and
      # parse_html_fragment gives the HTML fragment semantics the old
      # builder's `<<` had (entities, inline markup, raw ampersands).
      module HtmlTree
        module_function

        # An empty document for HTML fragment construction. The Moxml
        # element serializer writes the fragment; the HTML parser is not
        # involved, so there is no implicit html/body root to remove.
        def document
          Moxml.new.create_document
        end

        # Serialize a constructed fragment through the Moxml facade.
        # Moxml's element serializer writes U+00A0 literally; the HTML
        # serializer this replaces emitted the named reference.
        def serialize(node)
          node.to_xml.gsub("\u00a0", "&nbsp;")
        end

        def append_element(parent, name, attrs = {})
          el = parent.document.create_element(name)
          attrs.each do |key, value|
            el[key.to_s] = value.to_s unless value.nil?
          end
          parent.add_child(el)
          el
        end

        def append_fragment(parent, html)
          parent.document.context.parse_html_fragment(html.to_s).children
            .each { |child| parent.add_child(child) }
          parent
        end
      end

      # Builder surface for the legacy IsoDoc HTML parse helpers, which
      # write through a Nokogiri-Builder-shaped `out`: tag methods with
      # attributes and blocks, `<<` inserting HTML, and `#parent`
      # returning the current element to helpers that edit the tree
      # directly. Elements are created through Moxml; #parent hands out
      # the native node so those helpers (and IsoDoc's own table-tail
      # builder) keep operating on the tree.
      class IsodocHtmlBuilder
        def initialize(document)
          @document = document
          @current = document
        end

        attr_reader :document

        def parent
          @current.native
        end

        def <<(content)
          HtmlTree.append_fragment(@current, content)
          self
        end

        def text(content)
          @current.add_child(@document.create_text(content.to_s))
          self
        end

        def method_missing(name, *args, **kwargs, &block)
          tag = name.to_s.chomp("_")
          attrs = {}
          attrs.merge!(args.pop) if args.last.is_a?(Hash)
          attrs.merge!(kwargs)
          content = args.shift
          args.empty? or
            raise ArgumentError,
                  "unexpected arguments for #{tag}: #{args.inspect}"
          el = @document.create_element(tag)
          attrs.each { |key, value| el[key.to_s] = value.to_s }
          @current.add_child(el)
          unless content.nil?
            el.add_child(@document.create_text(content.to_s))
          end
          if block
            previous = @current
            @current = el
            begin
              block.arity <= 0 ? instance_eval(&block) : yield(self)
            ensure
              @current = previous
            end
          end
          self
        end

        def respond_to_missing?(_name, _include_private = false)
          true
        end
      end

      def dir_name_cleanse(name)
        path = Pathname.new(name)
        clean_regex = /[<>:"|?*\p{Zs}]/
        fallback_sym = "_"
        path.absolute? or return name.gsub(clean_regex, fallback_sym)
        File.join(path.dirname,
                  path.basename.to_s.gsub(clean_regex, fallback_sym))
      end

      def dup_bibitem(docid, bib)
        # XML handling goes through the Moxml facade; the member tree is
        # parsed on it too, so the replacement grafts as a Moxml node.
        newbib = Moxml.parse(hidden_bibitem_xml(docid), )
          .root
        newbib["id"] = bib["id"]
        bib["anchor"] and newbib["anchor"] = bib["anchor"]
        newbib
      end

      def hidden_bibitem_xml(docid)
        require "moxml"
        # Attachment members store their bibdata as a node, regular
        # members as the serialized string; normalise for Moxml.
        stored = @files.get(docid, :bibdata)
        xml = stored.is_a?(String) ? stored : stored.to_xml
        b = Moxml.parse(xml).root or return ""
        b.name = "bibitem"
        b["hidden"] = "true"
        b.at("./*[local-name() = 'ext']")&.remove
        b.to_xml
      end

      def get_bibitem_docid(bib, identifier)
        docid =
          bib.at(ns("./docidentifier[@type = 'metanorma-collection']")) ||
          bib.at(ns("./docidentifier[not(@type)]")) ||
          bib.at(ns("./docidentifier"))
        docid &&= docid_prefix(docid)
        if @files.get(docid) then docid
        else
          fail_update_bibitem(docid, identifier)
          nil
        end
      end

      def new_hidden_ref(xml)
        ins = xml.at(ns("bibliography")) or
          xml.root << "<bibliography/>" and ins = xml.at(ns("bibliography"))
        ins.at(ns("./references[@hidden = 'true']")) or
          ins.add_child("<references hidden='true' normative='false'/>").first
      end

      def strip_eref(eref)
        eref.xpath(ns("./locality | ./localityStack")).each(&:remove)
        eref.replace(eref.children)
      end

      def docid_to_citeas(bib)
        docid = bib.at(ns("./docidentifier[@primary = 'true']")) ||
          bib.at(ns("./docidentifier")) or return
        ::Metanorma::Collection::Util::key(docid_prefix(docid))
      end

      def collect_erefs(docxml, presxml)
        tag = presxml ? "fmt-eref" : "eref"
        docxml.xpath(ns("//#{tag}"))
          .each_with_object({ citeas: {}, bibitemid: {} }) do |i, m|
          m[:citeas][i["citeas"]] = true
          m[:bibitemid][i["bibitemid"]] = true
        end
      end

      def docid_xml(val)
        "<docidentifier type='repository'>current-metanorma-collection/" \
          "#{val}</docidentifier>"
      end

      def add_hidden_bibliography(xml, refs, current_id = nil)
        ins = new_hidden_ref(xml)
        current_html = if current_id
                         @files.get(current_id,
                                    :outputs)&.dig(:html)
                       else
                         nil
                       end
        refs.each do |k, v|
          url = @files.url(v, {})
          url = make_relative_path(current_html, url) if current_html
          ins << <<~XML
            <bibitem id="#{k}" anchor="#{k}">#{docid_xml(v)}<uri type='citation'>#{url}</uri></bibitem>
          XML
        end
      end

      def make_relative_path(from_file, to_file)
        return to_file if to_file.nil? || to_file.to_s.empty?
        return to_file if to_file.start_with?("http://", "https://", "#")

        from_dir = File.dirname(from_file)
        return to_file if from_dir == "."

        from_path = Pathname.new(from_dir)
        to_path = Pathname.new(to_file)
        to_path.relative_path_from(from_path).to_s
      end

      private

      def docid_prefix(docid)
        type = docid["type"]
        type == "metanorma-collection" and type = nil
        @c.decode(@isodoc
            .docid_prefix(type, docid.children.to_xml)).gsub(/\s/, " ")
      end

      def create_non_existing_directory(output_directory)
        !File.exist?(output_directory) and
          FileUtils.mkdir_p(output_directory)
      end

      def format_sort(formats)
        ret = []
        formats.include?(:xml) and ret << :xml
        formats.include?(:presentation) and ret << :presentation
        a = %i(presentation xml)
        ret + formats.reject { |i| a.include? i }
      end

      # @param options [Hash]
      # @raise [ArgumentError]
      def check_options(options)
        (options[:format].is_a?(Array) && (FORMATS & options[:format]).any?) or
          raise ArgumentError,
                "Need to specify formats (xml,html,pdf,pdf-portfolio,doc)"
      end

      def pdfconv(added_options)
        flavor, taste_opts, converter = pdfconv_prep
        fonts = [taste_opts[:fonts], added_options[:fonts]].compact.flatten
          .join(";")
        opts = @compile_options.merge(added_options.merge(taste_opts))
        opts[:fonts] = fonts
        converter.pdf_converter(
          PdfOptionsNode.new(flavor, opts, taste: @flavor),
        )
      end

      def pdfconv_prep
        flavor = Util::taste2flavor(@flavor).to_sym
        taste_opts = Util::taste2isodoc_attrs(@flavor, :pdf)
        conv_class = Metanorma::Core::Flavors.converter_for(flavor) or
          raise "No Metanorma converter registered for #{flavor}"
        [flavor, taste_opts, conv_class.for_model(flavor.to_s, nil)]
      end

      def fail_update_bibitem(docid, identifier)
        error = "[metanorma] Cannot find crossreference to document #{docid} " \
                "in document #{identifier}."
        @log&.add("METANORMA_2", nil, params: [docid, identifier])
        ::Metanorma::Util.log(error, :warning)
      end

      # Image relocation for collection rendering, in three ordered passes:
      # anchor every image target at the document that emitted it, then
      # inline SVGs, then encode what remains as data URIs.
      def datauri_encode(docxml, directory)
        anchor_image_targets(docxml, directory)
        inline_svg_images(docxml, directory)
        datauri_images(docxml, directory)
        docxml
      end

      # Image targets are emitted relative to the document that carries them
      # (metanorma#646). Each target must be anchored at the emitting
      # document's directory BEFORE it is resolved: the image service's datauri
      # fallback tries the process working directory first, so a relative
      # target was resolved against wherever the build happened to run --
      # picking a same-named file from the wrong tree, or missing both
      # bases and failing the render. Data URIs, remote URLs and absolute
      # paths carry their own base and pass through; a target that anchors
      # to an existing file is pinned to that absolute path, so only the
      # file's bytes reach the output and the output is build-directory
      # independent. A target that anchors to nothing keeps its emitted
      # form, so a missing image stays a build-independent dangling
      # reference.
      def anchor_image_targets(docxml, directory)
        docxml.xpath(ns("//image")).each do |i|
          anchor_image_target(i, directory)
        end
      end

      def inline_svg_images(docxml, directory)
        docxml.xpath(ns("//image")).each do |i|
          read_in_if_svg(i, directory.sub(%r{(?<!=/)$}, "/"))
        end
      end

      def datauri_images(docxml, directory)
        docxml.xpath(ns("//image")).each do |i|
          (i["src"] && !i["src"].empty?) or next
          i["src"] = Metanorma::Image.datauri(i["src"], directory)
        end
      end

      def anchor_image_target(img, directory)
        src = img["src"]
        anchorable_base?(src) or return
        path = File.expand_path(src, directory)
        File.file?(path) or return
        img["src"] = path
      end

      # A target whose base is already determined cannot be re-anchored.
      def anchorable_base?(src)
        return false if src.nil? || src.empty?

        !(Metanorma::Image.datauri?(src) ||
          Metanorma::Image.url?(src) ||
          Metanorma::Image.absolute_path?(src))
      end

      def read_in_if_svg(img, localdir)
        img["src"] or return
        if img.elements.map(&:name).include?("svg")
          img["src"] = nil
          return
        end
        path = Metanorma::Image.svgmap_rewrite_path(img["src"], localdir)
        svg = svg_in_path?(path) or return
        img.children = Moxml.parse(svg, strict: false).root
        img["src"] = nil
        true
      end

      def svg_in_path?(path)
        File.file?(path) or return false
        type = Marcel::MimeType.for(name: path) or return false
        type == "image/svg+xml" or return false
        svg = File.read(path, encoding: "utf-8") or return false
        svg
      end

      class PdfOptionsNode
        def initialize(flavor, options, taste: nil)
          p = Metanorma::Registry.instance.find_processor(Util::taste2flavor(flavor))
          if ::Metanorma::Util::FontistHelper
              .has_custom_fonts?(p, options, {}, taste: taste)
            @fonts_manifest =
              ::Metanorma::Util::FontistHelper.location_manifest(
                p, options, taste: taste,
                continue_without_fonts: options[:continue_without_fonts],
              )
          end
          @options = options
        end

        def attr(key)
          if key == "fonts-manifest" && @fonts_manifest
            @fonts_manifest
          else @options[key.to_sym]
          end
        end
      end

      # create the @meta class of isodoc, for populating Liquid,
      # with "navigation" set to the index bar.
      # extracted from the manifest
      def isodoc_populate
        @isodoc.info(@xml, nil)
        { navigation: indexfile(@manifest), nav_object: index_object(@manifest),
          bibdata: YAML.safe_load(@bibdata.to_yaml,
                                  permitted_classes: [Date, Symbol]),
          docrefs: liquid_docrefs(@manifest),
          "prefatory-content": isodoc_builder(@xml.at("//xmlns:prefatory-content")),
          "final-content": isodoc_builder(@xml.at("//xmlns:final-content")),
          doctitle: Array(@bibdata.title).first&.content,
          docnumber: Array(@bibdata.docidentifier).first&.content }.each do |k, v|
          v and @isodoc.meta.set(k, v)
        end
      end

      def isodoc_builder(node)
        node or return

        document = HtmlTree.document
        builder = IsodocHtmlBuilder.new(document)
        builder.div do |div|
          node.children.each { |n| @isodoc.parse(n, div) }
        end
        HtmlTree.serialize(document.root)
      end

      def eref2link(docxml, _presxml)
        isodoc = Metanorma::Presentation::XMLConvert.new({})
        isodoc.bibitem_lookup(docxml)
        isodoc.eref2link(docxml)
      end

      def error_anchor(erefs, docid)
        erefs.each do |e|
          msg = "<strong>** Unresolved reference to document #{docid} " \
                "from eref</strong>"
          e << msg
          strip_eref(e)
          @log&.add("METANORMA_3", e, params: [docid])
        end
      end

      def ns(xpath)
        @isodoc.ns(xpath)
      end
    end
  end
end
