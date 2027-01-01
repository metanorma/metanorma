# frozen_string_literal: true

require_relative "../core/presentation_model_cache"

module Metanorma
  module Docx
    # Converts a flavor document model (presentation XML) to a DOCX
    # package via Uniword.
    #
    #   presentation XML -> XmlPreparer -> root_class model -> Adapter
    #     -> Uniword builders -> .docx
    #
    # Dispatch is class-keyed via Renderers::Registry: each content type
    # maps to one renderer, found by exact class and then by ancestor.
    # A flavor subclass adds its own model classes by overriding
    # #register_renderers. A node with no renderer is walked, so its
    # children still render.
    #
    # Layout (A4; the front matter and the body are separate sections,
    # and PageFurniture draws header, footer, page numbers and logo):
    #   document title and cover lines (bibdata)
    #   boilerplate (copyright, license, legal, feedback statements)
    #   table of contents
    #   preface (abstract, foreword, introduction, preface clauses)
    #   sections in displayorder, annexes, bibliography, colophon, index
    #
    # The output is always a DOCX package, whatever the extension of the
    # output name (.doc included).
    class Adapter
      include ModelUtils

      attr_reader :context, :resolver

      # (model_class, renderer_class) pairs for renderers that share the
      # standard (resolver, context, inline_renderer, walker) constructor.
      BLOCK_RENDERERS = [
        [Metanorma::Document::Components::MultiParagraph::AdmonitionBlock,
         Renderers::AdmonitionRenderer],
        [Metanorma::Document::Components::MultiParagraph::QuoteBlock,
         Renderers::QuoteRenderer],
        [Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
         Renderers::ExampleRenderer],
        [Metanorma::Document::Components::Blocks::NoteBlock,
         Renderers::NoteRenderer],
        [Metanorma::Document::Components::Paragraphs::ParagraphBlock,
         Renderers::ParagraphRenderer],
        [Metanorma::Document::Components::Lists::OrderedList,
         Renderers::OrderedListRenderer],
        [Metanorma::Document::Components::Lists::UnorderedList,
         Renderers::UnorderedListRenderer],
        [Metanorma::Document::Components::Tables::TableBlock,
         Renderers::TableRenderer],
        [Metanorma::Document::Components::Blocks::RequirementModel,
         Renderers::ProvisionRenderer],
        [Metanorma::Document::Components::Blocks::RecommendationModel,
         Renderers::ProvisionRenderer],
        [Metanorma::Document::Components::Blocks::PermissionModel,
         Renderers::ProvisionRenderer],
      ].freeze

      SECTION_RENDERERS = [
        [Metanorma::Standoc::Document::Sections::AnnexSection,
         Renderers::AnnexRenderer],
        [Metanorma::Standoc::Document::Sections::TermsSection,
         Renderers::TermsSectionRenderer],
        [Metanorma::Standoc::Document::Sections::ClauseSection,
         Renderers::ClauseRenderer],
        # Preface clauses (standoc maps preface <clause> to ContentSection).
        [Metanorma::Standoc::Document::Sections::ContentSection,
         Renderers::ClauseRenderer],
        [Metanorma::Standoc::Document::Sections::DefinitionSection,
         Renderers::DefinitionSectionRenderer],
        [Metanorma::Standoc::Document::Sections::StandardReferencesSection,
         Renderers::ReferencesRenderer],
        [Metanorma::Document::Components::Sections::ReferencesSection,
         Renderers::ReferencesRenderer],
        [Metanorma::Standoc::Document::Terms::Term,
         Renderers::TermRenderer],
        [Metanorma::Document::Components::BibData::BibliographicItem,
         Renderers::BibliographyRenderer],
        [Metanorma::Standoc::Document::Blocks::AmendBlock,
         Renderers::AmendRenderer],
      ].freeze

      # (model_class, renderer_class) pairs for renderers with a no-arg
      # constructor.
      SPECIAL_RENDERERS = [
        [Metanorma::Document::Components::EmptyElements::PageBreakElement,
         Renderers::PageBreakRenderer],
        [Metanorma::Document::Components::EmptyElements::HorizontalRuleElement,
         Renderers::HorizontalRuleRenderer],
        [Metanorma::Document::Components::IdElements::Bookmark,
         Renderers::NullRenderer],
      ].freeze

      # Blocks whose renderers emit plain paragraphs without a bookmark
      # of their own: the block's id/anchor lands on the first paragraph
      # it produces, so the id stays a valid anchor target.
      ANCHORED_BLOCKS = [
        Metanorma::Document::Components::MultiParagraph::AdmonitionBlock,
        Metanorma::Document::Components::MultiParagraph::QuoteBlock,
        Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
        Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
        Metanorma::Document::Components::Blocks::NoteBlock,
        Metanorma::Document::Components::Lists::OrderedList,
        Metanorma::Document::Components::Lists::UnorderedList,
        Metanorma::Document::Components::Lists::DefinitionList,
        Metanorma::Document::Components::Blocks::RequirementModel,
        Metanorma::Document::Components::Blocks::RecommendationModel,
        Metanorma::Document::Components::Blocks::PermissionModel,
      ].freeze

      # A4 portrait with one-inch margins, in twips.
      PAGE_WIDTH = 11_906
      PAGE_HEIGHT = 16_838
      PAGE_MARGINS = { top: 1440, bottom: 1440, left: 1440, right: 1440,
                       header: 720, footer: 720, gutter: 0 }.freeze
      TEXT_WIDTH = PAGE_WIDTH - PAGE_MARGINS[:left] - PAGE_MARGINS[:right]

      # @param root_class [Class] the flavor's document root model
      # @param style_mapping_config [String, nil] a YAML style mapping with
      #   the keys of style_mapping.yml (default: that file)
      # @param base_dir [String, nil] the folder relative image paths start
      #   from (default: that of the presentation XML file)
      # @param page_options [Hash] header, footer, logo: the keywords of
      #   PageFurniture
      # @param model_cache [Metanorma::Core::PresentationModelCache, nil] the
      #   presentation model cache to read and store parsed models in (default:
      #   the cache bound to the current thread, {PresentationModelCache.with})
      def initialize(root_class: Metanorma::Standoc::Document::Root,
                     style_mapping_config: nil, base_dir: nil,
                     model_cache: nil, **page_options)
        @base_dir = base_dir
        @page_options = page_options
        @root_class = root_class
        @model_cache = model_cache
        @style_mapping = StyleMapping.new(config_path: style_mapping_config)
        @context = Context.new
        @resolver = StyleResolver.new(@style_mapping, @context)
      end

      # Convert presentation XML (a string or a file path) to DOCX.
      def convert(xml_input, output_path)
        preparer = XmlPreparer.new
        root = prepared_root(preparer, xml_input)
        model = parse_xml(root || preparer.source_xml(xml_input))
        convert_model(model, output_path,
                      xml: root,
                      toc_levels: preparer.toc_levels,
                      source_dir: source_dir(xml_input))
      end

      # The prepared root element of +xml_input+, or nil when the input
      # is malformed (the model parse then rejects the text).
      def prepared_root(preparer, xml_input)
        root = preparer.parse(xml_input)&.root or return

        preparer.prepare_root(root)
      end

      COLLECTION_MEMBERS = "/*/*[local-name()='doc-container']/" \
                           "*[local-name()='metanorma']"

      # Accept a presentation file or the collection XML before alignment.
      # Keep one builder and one set of bookmark and relationship IDs for
      # the package. Each inline document has its own cover, ToC and body.
      # Attachment containers have no metanorma root.
      def convert_collection(xml_input, output_path)
        directory = source_dir(xml_input)
        xml = directory ? File.read(xml_input, encoding: "UTF-8") : xml_input
        collection = Moxml.parse(xml)
        doc = start_document(directory)
        append_collection_content(doc, collection, :prefatory)
        append_members(doc, collection.xpath(COLLECTION_MEMBERS))
        append_collection_content(doc, collection, :final)
        set_collection_title(doc, collection)
        save_document(doc.model, output_path)
      end

      # Convert an already-parsed model to DOCX. The cover is read from
      # +xml+, the prepared Moxml tree the model was parsed from (or an
      # XML string), which keeps the bibdata elements the model does not
      # map; +toc_levels+ is the depth of the table of contents;
      # +source_dir+ is the folder of the XML file.
      def convert_model(model, output_path, xml: nil, toc_levels: nil,
                        source_dir: nil)
        doc = start_document(source_dir)
        render_model(doc, model, xml: xml, toc_levels: toc_levels, last: true)
        CoreProperties.new(model).apply(doc.model)
        save_document(doc.model, output_path)
      end

      protected

      # Hook for flavor subclasses: register renderers for the flavor's
      # own model classes. Runs after the shared registrations, so an
      # entry here wins for its class.
      def register_renderers(_registry); end

      # Hook for flavor subclasses: draw the flavor's logo at the head of
      # the cover; truthy when drawn. By default, the logo the caller gave.
      def render_cover_logo(doc)
        @page.draw_logo(doc, :top)
      end

      private

      def start_document(directory)
        doc = create_document
        reset_state(doc)
        @context.base_dir = @base_dir || directory
        doc
      end

      def set_collection_title(doc, collection)
        title = collection.at_xpath("/*/*[local-name()='bibdata']/" \
                                    "*[local-name()='title']")&.text
        doc.model.core_properties.title = title if title
      end

      def append_members(doc, members)
        members.each_with_index do |member, index|
          append_member(doc, member, last: index == members.size - 1)
        end
      end

      # Collection#prefatory_extract_xml keeps the children of either
      # sections or preface. Render just those children, without a member
      # cover, table of contents or section numbering.
      def append_collection_content(doc, collection, position)
        model = collection_content_model(collection, position)
        return unless model

        @inline_renderer.footnote_cache.clear
        doc.page_break if position == :final
        @preface_renderer.render(model.preface, doc) if model.preface
        walk_mixed_content(model.sections.clause.first, doc) if model.sections
        doc.page_break if position == :prefatory
      end

      def collection_content_model(collection, position)
        node = collection.at_xpath("/*/*[local-name()='#{position}-content']")
        return if !node || node.element_children.empty?

        root = collection_content_root(collection, node)
        XmlPreparer.new.prepare_root(root)
        parse_xml(root)
      end

      # The collection prefatory/final content under the <metanorma> root
      # the model parses, built in memory from the parsed collection.
      def collection_content_root(collection, node)
        document = collection.context.create_document
        root = document.create_element("metanorma")
        document.root = root
        wrapper = collection_content_wrapper(document, node)
        target = content_target(wrapper)
        node.children.each { |child| target.add_child(child.dup) }
        root.add_child(wrapper)
        root
      end

      def collection_content_wrapper(document, node)
        preface = node.element_children.any? do |child|
          TocBuilder::PREFACE_ATTRS.include?(child.name.to_sym)
        end
        return document.create_element("preface") if preface

        # Only a clause maps both loose blocks and nested clauses. Walk
        # its children directly so the wrapper adds no heading level.
        sections = document.create_element("sections")
        sections.add_child(document.create_element("clause"))
        sections
      end

      # The element that holds the content inside its wrapper.
      def content_target(wrapper)
        return wrapper unless wrapper.name == "sections"

        wrapper.element_children.first
      end

      def append_member(doc, member, last:)
        preparer = XmlPreparer.new
        root = preparer.prepare_root(member)
        @inline_renderer.footnote_cache.clear
        render_model(doc, parse_xml(root),
                     xml: root, toc_levels: preparer.toc_levels, last: last)
      end

      def render_model(doc, model, xml:, toc_levels:, last:)
        @toc_builder.levels = toc_levels || TocBuilder::DEFAULT_LEVELS
        @bibdata = cover_bibdata(model, xml)
        @page.read(@bibdata)
        visit_root(model, doc)
        @page.finish(doc, last: last)
      end

      # The <bibdata> read once per conversion for the cover and page
      # fields; nil when the document has none.
      def cover_bibdata(model, xml)
        source = xml || (attribute_value(model, :bibdata) && model.to_xml)
        Bibdata.extract(source)
      end

      # The folder of +xml_input+ when it is a file path, not XML.
      def source_dir(xml_input)
        return unless xml_input.is_a?(String) && File.exist?(xml_input)

        File.dirname(File.absolute_path(xml_input))
      end

      def parse_xml(xml)
        cache = @model_cache || Metanorma::Core::PresentationModelCache.current
        return parse_model_with_ordering(@root_class, xml) unless cache

        cache.fetch_model(xml, @root_class) do
          parse_model_with_ordering(@root_class, xml)
        end
      end

      def create_document
        doc = Uniword::Builder::DocumentBuilder.new
        StyleSheet.new(@style_mapping).apply(doc.model)
        doc
      end

      def save_document(model, output_path)
        Uniword::DocumentWriter.new(model).save(output_path, format: :docx)
      end

      def reset_state(doc)
        @context = Context.new
        @context.text_width = TEXT_WIDTH
        @context.body_width = TEXT_WIDTH
        @resolver = StyleResolver.new(@style_mapping, @context)
        @page = PageFurniture.new(@resolver, **@page_options)
        @inline_renderer = InlineRenderer.new(@context, @resolver, doc)
        build_renderers
        build_registry
        @inline_renderer.comment_id_lookup = method(:lookup_comment_id)
      end

      def build_renderers
        @walker = Renderers::Walker.new(->(node, d) { dispatch(node, d) })
        build_block_renderers
        build_zone_renderers
      end

      # Renderers the registry hands out for blocks.
      def build_block_renderers
        @formula_renderer = FormulaRenderer.new(@resolver, @inline_renderer,
                                                context: @context,
                                                walker: @walker)
        @sourcecode_renderer =
          SourcecodeRenderer.new(@resolver, @inline_renderer,
                                 block_dispatcher: @walker.method(:dispatch))
        @image_renderer = new_renderer(Renderers::ImageRenderer)
      end

      # Renderers the root layout calls directly.
      def build_zone_renderers
        @toc_builder = TocBuilder.new(@resolver, @inline_renderer, @context)
        @comment_renderer = CommentRenderer.new(@resolver, @inline_renderer)
        @preface_renderer = new_renderer(PrefaceRenderer)
        @boilerplate_renderer = new_renderer(BoilerplateRenderer)
        @cover_renderer = CoverRenderer.new(resolver: @resolver)
        @indexsect_renderer = IndexsectRenderer.new(
          resolver: @resolver, inline_renderer: @inline_renderer,
          walker: @walker
        )
        @colophon_renderer = ColophonRenderer.new(walker: @walker)
      end

      # Every content type the adapter dispatches is registered here;
      # +#dispatch+ walks the children of anything else.
      def build_registry
        @registry = Renderers::Registry.new do |registry|
          register_shared_renderers(registry)
          register_renderers(registry)
        end
      end

      def register_shared_renderers(registry)
        (BLOCK_RENDERERS + SECTION_RENDERERS).each do |model, renderer|
          registry.register(model, new_renderer(renderer))
        end
        SPECIAL_RENDERERS.each do |model, renderer|
          registry.register(model, renderer.new)
        end
        register_cached_renderers(registry)
      end

      def register_cached_renderers(registry)
        cached_renderers.each do |model, renderer|
          registry.register(model, renderer)
        end
      end

      # (model_class, renderer instance) pairs for renderers built with
      # extra wiring (the figure takes the image renderer).
      def cached_renderers
        components = Metanorma::Document::Components
        figure = new_renderer(Renderers::FigureRenderer,
                              image_renderer: @image_renderer.method(:call))
        [[components::Lists::DefinitionList,
          new_renderer(Renderers::DefinitionListRenderer)],
         [components::AncillaryBlocks::FigureBlock, figure],
         [components::IdElements::Image, @image_renderer],
         [components::AncillaryBlocks::SourcecodeBlock, @sourcecode_renderer],
         [components::AncillaryBlocks::FormulaBlock, @formula_renderer]]
      end

      def new_renderer(klass, **extras)
        klass.new(resolver: @resolver, context: @context,
                  inline_renderer: @inline_renderer, walker: @walker,
                  **extras)
      end

      def lookup_comment_id(annotation_target_id)
        @comment_renderer.lookup_comment_id(annotation_target_id)
      end

      # ── Root-level layout ──────────────────────────────────────────

      def visit_root(model, doc)
        render_annotations(model, doc)
        render_cover(model, doc)
        render_boilerplate(model, doc)
        render_toc(model, doc)
        visit_body(model, doc)
        render_back_matter(model, doc)
      end

      # Preface, sections, annexes and bibliography, in that order.
      def visit_body(model, doc)
        render_preface(model, doc)
        sections = attribute_value(model, :sections)
        visit_sections(sections, doc) if sections
        attribute_collection(model, :annex).each { |a| dispatch(a, doc) }
        bibliography = attribute_value(model, :bibliography)
        visit_bibliography(bibliography, doc) if bibliography
      end

      # The preface starts a page after the contents, and the body one
      # after the front matter.
      def render_preface(model, doc)
        preface = attribute_value(model, :preface)
        if preface
          doc.page_break
          @preface_renderer.render(preface, doc)
        end
        return if @page.end_front_matter(doc)

        doc.page_break unless preface
      end

      # Comments are collected before the body so the inline renderer
      # can anchor them where their targets are drawn.
      def render_annotations(model, doc)
        container = attribute_value(model, :annotation_container)
        @comment_renderer.render(container, doc) if container
      end

      # The bibdata title heads the cover. A body title paragraph is
      # still rendered in place (ParagraphRenderer).
      def render_title(model, doc)
        title = CoreProperties.new(model).title
        return unless title

        para = Uniword::Builder::ParagraphBuilder.new
        style = @resolver.paragraph_style(:title)
        para.style = style if style
        para << title
        doc << para
      end

      # The logo, title and bibdata lines, on a page of their own when
      # there is more than the title.
      def render_cover(model, doc)
        top = render_cover_logo(doc)
        render_title(model, doc)
        lines = @cover_renderer.render(@bibdata, doc)
        bottom = @page.draw_logo(doc, :bottom)
        doc.page_break if top || bottom || !lines.empty?
      end

      # Copyright, license, legal and feedback statements, on a page of
      # their own between the cover and the table of contents.
      def render_boilerplate(model, doc)
        boilerplate = attribute_value(model, :boilerplate)
        return unless boilerplate

        drawn = Renderers::Anchoring.first_paragraph_added(doc) do
          @boilerplate_renderer.render(boilerplate, doc)
        end
        doc.page_break if drawn
      end

      def render_toc(model, doc)
        @toc_builder.render(model, doc)
      end

      def render_back_matter(model, doc)
        colophon = attribute_value(model, :colophon)
        @colophon_renderer.render(colophon, doc) if colophon
        indexsect = attribute_value(model, :indexsect)
        @indexsect_renderer.render(indexsect, doc) if indexsect
      end

      # Walk the children of <sections> in +displayorder+ order rather
      # than raw XML order: the presentation XML places <references> at
      # the end of <sections> regardless of its displayorder value, so
      # the walk reorders to keep "Normative references" between
      # "Scope" and "Terms and definitions".
      def visit_sections(sections, doc)
        children = []
        each_ordered_element(sections) do |type, obj|
          children << obj unless type == :text
        end
        children.sort_by { |child| display_order_of(child) }.each do |child|
          dispatch(child, doc)
        end
      end

      def display_order_of(node)
        return 999_999 unless node.is_a?(Lutaml::Model::Serializable)
        return 999_999 unless node.class.attributes.key?(:displayorder)

        node.displayorder || 999_999
      end

      def visit_bibliography(bib, doc)
        @context.with_bibliography do
          attribute_collection(bib, :references).each do |refs|
            visit_references_section(refs, doc)
          end
          attribute_collection(bib, :clause).each { |c| dispatch(c, doc) }
        end
      end

      def visit_references_section(refs_sect, doc)
        render_references_title(refs_sect, doc)
        is_normative = refs_sect.normative.to_s == "true"
        @context.with_normative(value: is_normative) do
          walk_mixed_content(refs_sect, doc)
          render_section_admonitions(refs_sect, doc)
        end
      end

      def render_references_title(refs_sect, doc)
        title = refs_sect.fmt_title || refs_sect.title
        return unless title

        para = Uniword::Builder::ParagraphBuilder.new
        para.style = @resolver.paragraph_style(:bibliography)
        renderer = @registry.lookup(refs_sect.class)
        renderer.with_bookmark(refs_sect, para) do
          @inline_renderer.render_heading(title, para)
        end
        doc << para
      end

      # Admonition children of the references section (an editorial note
      # after the reference list) render after the walked content: the
      # section model is unordered, so the walk cannot place them.
      def render_section_admonitions(refs_sect, doc)
        attribute_collection(refs_sect, :admonition).each do |admonition|
          dispatch(admonition, doc)
        end
      end

      # ── Block dispatch ─────────────────────────────────────────────

      # Dispatch entry point used by Renderers::Walker.
      def dispatch(node, doc)
        renderer = @registry.lookup(node.class)
        return walk_mixed_content(node, doc) unless renderer
        return renderer.render(node, doc) unless anchored_block?(node)

        render_anchored(renderer, node, doc)
      end

      def anchored_block?(node)
        ANCHORED_BLOCKS.any? { |klass| node.is_a?(klass) }
      end

      def render_anchored(renderer, node, doc)
        result = nil
        first = Renderers::Anchoring.first_paragraph_added(doc) do
          result = renderer.render(node, doc)
        end
        Renderers::Anchoring.anchor(@context, node, first) if first
        result
      end

      def walk_mixed_content(node, doc)
        @walker.walk(node, doc)
      end
    end
  end
end
