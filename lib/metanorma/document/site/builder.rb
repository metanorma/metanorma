# frozen_string_literal: true

require "fileutils"
require "json"
require "pathname"
require_relative "graph"
require_relative "link_resolver"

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

        def initialize(collection, documents:, directories: {}, flavor: nil)
          @documents = documents
          @directories = directories
          @flavor_options = flavor ? { flavor: flavor } : {}
          @graph = Graph.new(collection, documents: documents)
          @resolver = LinkResolver.new(@graph)
          @addresses = @resolver.addresses
          @roots = @graph.roots.to_h { |root| [root.document_key, root] }
          @missing_assets = []
        end

        def build(out_dir)
          FileUtils.mkdir_p(out_dir)
          pages = [*@graph.roots, *@graph.nodes]
          pages.each { |node| write_page(out_dir, node) }
          write_index(out_dir)
          report = make_report(pages)
          File.write(File.join(out_dir, "site-report.json"),
                     JSON.pretty_generate(report.to_h))
          report
        end

        private

        def write_page(out_dir, node)
          path = File.join(out_dir, @addresses.file(node))
          FileUtils.mkdir_p(File.dirname(path))
          File.write(path, with_page_state(out_dir, node) { render(node) })
        end

        def render(node)
          document = @documents.fetch(node.document_key)
          renderer = Html::Generator.renderer_for(document, **@flavor_options).new
          renderer.extend(Html::SitePage)
          renderer.site_page = Html::SitePage::Page.new(
            node: node, graph: @graph, resolver: @resolver,
          )
          renderer.link_resolver = @resolver.page_links(node)
          renderer.generate_full_document(document, **@flavor_options)
        end

        def write_index(out_dir)
          documents = @graph.roots.map do |root|
            { "href" => @addresses.file(root), "title" => document_title(root) }
          end
          renderer = Html::BaseRenderer.new
          File.write(File.join(out_dir, "index.html"),
                     renderer.render_liquid("_site_index.html.liquid",
                                            "title" => "Documents",
                                            "documents" => documents))
        end

        def document_title(root)
          title = Array(val(val(root.model, :bibdata), :title)).first
          text = PlainText.call(title).to_s.strip
          text.empty? ? root.document_key : text
        end

        # Page-specific values written into the model for one render and
        # restored afterwards. Images with a relative file path are copied
        # beside their document and pointed at by a path relative to the
        # page. A section without an id gets its generated anchor as id so its
        # heading and contents list entry link to something; a section model
        # that has no id attribute is wrapped in the anchor by the page
        # renderer instead.
        def with_page_state(out_dir, node)
          images = owned_images(node)
          originals = images.map(&:source)
          images.each { |image| place_image(out_dir, node, image) }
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

        def place_image(out_dir, node, image)
          source = image.source.to_s
          return if source.empty? || source.match?(LinkResolver::EXTERNAL)

          from = File.expand_path(source, @directories.fetch(node.document_key, "."))
          target = asset_target(out_dir, node.document_key, source)
          unless File.file?(from) && target
            @missing_assets << { document: node.document_key, source: source }
            return
          end

          FileUtils.mkdir_p(File.dirname(target))
          FileUtils.cp(from, target)
          image.source = Pathname.new(target).relative_path_from(
            Pathname.new(File.join(out_dir, @addresses.file(node))).dirname,
          ).to_s
        end

        # Where an image is copied: under the document's folder, with every
        # ".." of its source written as "_up", so it can never leave OUTDIR.
        def asset_target(out_dir, key, source)
          parts = source.split("/").reject { |part| part.empty? || part == "." }
            .map { |part| part == ".." ? "_up" : part }
          folder = @addresses.document_segment(@roots.fetch(key))
          target = File.expand_path(File.join(out_dir, folder, "assets", *parts))
          target if target.start_with?("#{File.expand_path(out_dir)}#{File::SEPARATOR}")
        end

        def owned_images(node)
          found = []
          walk = lambda do |model|
            ModelTree.children(model).each do |name, child|
              next if Graph::SECTIONS.include?(name) || Graph::CONTAINERS.include?(name)

              found << child if child.is_a?(Components::IdElements::Image)
              walk.call(child)
            end
          end
          walk.call(node.model)
          ModelTree.container_content(node.model).each { |pair| walk.call(pair.last) } if node.parent.nil?
          found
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
