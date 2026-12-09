# frozen_string_literal: true

require "fileutils"
require "json"
require "pathname"
require_relative "graph"
require_relative "asset_paths"
require_relative "link_resolver"
require_relative "output_writer"
require_relative "reading_order"

module Metanorma
  module Document
    module Site
      # Builds a multi-page site from a collection: one page per section, one
      # page per document, and an index of documents. Every page is rendered
      # by the ordinary HTML renderer (see Html::SitePage), so a section reads
      # the same as in the single-page output.
      #
      #   Builder.new(collection, documents: {key => model},
      #               directories: {key => source_dir}).build(out_dir)
      class Builder
        include ModelAccess

        # missing_links lists every missing target; missing_by_class and
        # duplicate_anchors (counts per class) are the readable summary.
        # Citation-class misses name works outside the collection and do not
        # fail a build; any other missing target does.
        Report = Struct.new(:pages, :links, :missing_links, :missing_by_class,
                            :missing_assets, :duplicate_anchors,
                            :generated_ids, :source_relative_links, keyword_init: true) do
          def to_h
            { pages: pages, links: links, missing_by_class: missing_by_class,
              missing_links: missing_links, missing_assets: missing_assets,
              duplicate_anchors: duplicate_anchors,
              sections_without_id: generated_ids,
              source_relative_links: source_relative_links }
          end

          def failed?
            missing_by_class.except("citation").any? || missing_assets.any?
          end
        end

        # files is {key => path of the member's presentation XML}: it lets
        # links between members written as file paths resolve. title names
        # the collection on its cover.
        def initialize(collection, documents:, directories: {}, flavor: nil,
                       files: {}, title: nil)
          @documents = documents
          @directories = directories
          @title = title
          @flavor_options = flavor ? { flavor: flavor } : {}
          @graph = Graph.new(collection, documents: documents)
          @resolver = LinkResolver.new(@graph, members: files)
          @addresses = @resolver.addresses
          @roots = @graph.roots.to_h { |root| [root.document_key, root] }
          @missing_assets = []
          @assets = AssetPaths.new
          @order = ReadingOrder.new(@graph)
          @placed = {}.compare_by_identity
        end

        def build(out_dir)
          @writer = OutputWriter.new(File.expand_path(out_dir))
          place_images
          pages = [*@graph.roots, *@graph.nodes]
          pages.each { |node| write_page(node) }
          write_index
          report = make_report(pages)
          @writer.write("site-report.json", JSON.pretty_generate(report.to_h))
          report
        end

        private

        def write_page(node)
          @writer.write(@addresses.file(node), with_page_state(node) { render(node) })
        end

        def render(node)
          document = @documents.fetch(node.document_key)
          renderer = Html::Generator.renderer_for(document, **@flavor_options).new
          renderer.extend(Html::SitePage)
          renderer.site_page = Html::SitePage::Page.new(
            node: node, graph: @graph, resolver: @resolver, order: @order,
          )
          renderer.link_resolver = @resolver.page_links(node)
          renderer.generate_full_document(document, **@flavor_options)
        end

        def write_index
          documents = @graph.roots.map do |root|
            { "href" => @addresses.url(@addresses.file(root)), "title" => document_title(root) }
          end
          renderer = Html::BaseRenderer.new
          @writer.write("index.html",
                        renderer.render_liquid("_site_index.html.liquid",
                                               "title" => @title || "Documents",
                                               "documents" => documents))
        end

        def document_title(root)
          title = Array(val(val(root.model, :bibdata), :title)).first
          text = PlainText.call(title).to_s.strip
          text.empty? ? root.document_key : text
        end

        # Page-specific values written into the model for one render and
        # restored afterwards. Every image of the document is pointed at its
        # copy by a path relative to the page, whichever page ends up showing
        # it (a cover note, say, is shown on the document page). A section
        # without an id gets its generated anchor as id so its heading and
        # contents list entry link to something; a section model that has no
        # id attribute is wrapped in the anchor by the page renderer instead.
        def with_page_state(node)
          images = @placed.keys.select { |image| @placed[image][:key] == node.document_key }
          originals = images.map(&:source)
          images.each do |image|
            file = @placed[image][:file]
            image.source = @addresses.url_between(@addresses.file(node), file) if file
          end
          generated = node.parent && node.source_id.to_s.empty? && id_model?(node)
          node.model.id = node.anchor if generated
          yield
        ensure
          images&.zip(originals) { |image, source| image.source = source }
          node.model.id = nil if generated
        end

        def id_model?(node)
          node.model.class.attributes.key?(:id)
        end

        # Copies every local image once and records where it went. An image
        # whose file is missing is reported and left as written.
        def place_images
          @graph.roots.each do |root|
            images_in(root.model).each do |image|
              @placed[image] = { key: root.document_key, file: place_image(root.document_key, image) }
            end
          end
        end

        def place_image(key, image)
          source = image.source.to_s
          return if source.empty? || !UrlSafety.relative?(source)

          from = File.expand_path(source, @directories.fetch(key, "."))
          unless File.file?(from)
            @missing_assets << { document: key, source: source }
            return
          end

          file = @assets.destination(@addresses.document_segment(@roots.fetch(key)), from, source)
          @writer.copy(from, file)
          file
        end

        def images_in(model)
          ModelTree.children(model).flat_map do |_, child|
            [*(child if child.is_a?(Components::IdElements::Image)), *images_in(child)]
          end
        end

        def make_report(pages)
          Report.new(
            pages: pages.size,
            links: @resolver.counts,
            missing_links: @resolver.missing.map { |doc, target| "#{doc}: #{target}" },
            missing_by_class: @resolver.missing_by_class,
            missing_assets: @missing_assets.uniq,
            duplicate_anchors: @resolver.registry.duplicates.map { |d| d[:class] }.tally,
            generated_ids: @resolver.registry.generated.size,
            source_relative_links: @resolver.source_relative_count,
          )
        end
      end
    end
  end
end
