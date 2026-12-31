# frozen_string_literal: true

require "fileutils"
require "json"
require "pathname"
require_relative "graph"
require_relative "asset_paths"
require_relative "collection_files"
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

        # The ids of a page just rendered by this builder, to check the
        # fragments links point at (the builder's own output, not a document).
        PAGE_ID = /\sid="([^"]*)"/

        # missing_links lists every missing target; missing_by_class and
        # duplicate_anchors (counts per class) are the readable summary.
        # Citation-class misses name works outside the collection and do not
        # fail a build; any other missing target does.
        Report = Struct.new(:pages, :links, :missing_links, :missing_by_class,
                            :missing_assets, :duplicate_anchors,
                            :generated_ids, :source_relative_links,
                            :carried_files, :missing_files, :carried_broken_links,
                            :not_carried, :broken_fragments, :documents, :unmapped_hotspots,
                            :failed_members,
                            keyword_init: true) do
          def to_h
            { pages: pages, links: links, missing_by_class: missing_by_class,
              missing_links: missing_links, missing_assets: missing_assets,
              duplicate_anchors: duplicate_anchors,
              sections_without_id: generated_ids,
              source_relative_links: source_relative_links,
              carried_files: carried_files, missing_files: missing_files,
              carried_broken_links: carried_broken_links,
              unmapped_hotspots: unmapped_hotspots,
              not_carried: not_carried,
              broken_fragments: broken_fragments, documents: documents,
              **(failed_members ? { failed_members: failed_members } : {}),
              gate: gate }
          end

          def failed?
            gate_failures.any?
          end

          # What a CI gate reads: pass is false when any of reasons applies.
          def gate
            { pass: !failed?, reasons: gate_failures }
          end

          private

          def gate_failures
            { "missing links" => missing_by_class.except("citation").values.sum,
              "missing assets" => missing_assets.size,
              "missing files" => Array(missing_files).size,
              "broken fragments" => Array(broken_fragments).size,
              "failed members" => Array(failed_members).size }
              .select { |_, count| count.positive? }.map { |name, count| "#{count} #{name}" }
          end
        end

        # files is {key => path of the member's presentation XML}: it lets
        # links between members written as file paths resolve. title names
        # the collection on its cover. root is the build folder whose files
        # beside the documents (schema pages, attachments) go into the site.
        # rubocop:disable Metrics/ParameterLists
        def initialize(collection, documents:, directories: {}, flavor: nil,
                       files: {}, title: nil, root: nil, resolver: nil,
                       site: nil, theme: nil)
          # rubocop:enable Metrics/ParameterLists
          @documents = documents
          @member_files = files
          @collection_files = root && CollectionFiles.new(root)
          @directories = directories
          @title = title
          @site = site
          @theme = theme
          @flavor_options = flavor ? { flavor: flavor } : {}
          @graph = Graph.new(collection, documents: documents, hash_content: false)
          @resolver = resolver&.tap { |given| given.enter(@graph) } ||
            LinkResolver.new(@graph, members: files, files: @collection_files)
          @addresses = @resolver.addresses
          @roots = @graph.roots.to_h { |root| [root.document_key, root] }
          @missing_assets = []
          @assets = AssetPaths.new
          @order = ReadingOrder.new(@graph)
          @placed = {}.compare_by_identity
          @placed_by_document = {}
          @page_ids = {}
          @numbering_cache = {}.compare_by_identity
          @nav_cache = {}.compare_by_identity
          @sections_by_model = nil
        end

        def build(out_dir)
          pages = write_pages(OutputWriter.new(File.expand_path(out_dir)))
          served = carry_files
          write_index(served)
          report = make_report(pages, served)
          @writer.write("site-report.json", JSON.pretty_generate(report.to_h))
          report
        end

        # The ids of each page written, and the images that were not found.
        attr_reader :page_ids, :missing_assets

        # Renders every page of the collection into writer; returns the nodes.
        def write_pages(writer)
          @writer = writer
          place_images
          [*@graph.roots, *@graph.nodes].each { |node| write_page(node) }
        end

        # The model tree nodes of this build, by identity: hashing a model
        # hashes its whole subtree. Every page walks the same nodes, so
        # the map is built once and shared by all their renderers.
        def sections_by_model
          @sections_by_model ||=
            @graph.nodes.each_with_object({}.compare_by_identity) do |node, map|
              map[node.model] = node
            end
        end

        private

        def write_page(node)
          html = with_page_state(node) { render(node) }
          @page_ids[@addresses.file(node)] = html.scan(PAGE_ID).flatten.to_set
          @writer.write(@addresses.file(node), html)
        end

        def render(node)
          document = @documents.fetch(node.document_key)
          renderer = new_renderer(document)
          renderer.site_page = site_page_for(node)
          renderer.link_resolver = @resolver.page_links(node)
          options = @flavor_options.dup
          options[:theme] = @theme if @theme
          renderer.generate_full_document(document, **options)
        end

        def site_page_for(node)
          Html::SitePage::Page.new(
            node: node, graph: @graph, resolver: @resolver, order: @order,
            nav_cache: @nav_cache, site: @site,
            sections_by_model: sections_by_model
          )
        end

        # The printed numbers belong to the document, not to the page, so
        # one labeller per document serves all of its pages.
        module SharedNumbering
          attr_writer :numbering_cache

          private

          def flavor_numbering
            @numbering_cache.fetch(@document) { @numbering_cache[@document] = super }
          end
        end

        def new_renderer(document)
          renderer = Html::Generator.renderer_for(document, **@flavor_options).new
          renderer.extend(Html::SitePage)
          renderer.extend(SharedNumbering)
          renderer.numbering_cache = @numbering_cache
          renderer
        end

        # Copies the carried folders and every file a page links to; returns
        # all the files the site holds beside its pages, relative to the root.
        def carry_files
          return [] unless @collection_files

          served = (@collection_files.carried + @resolver.used_files).uniq.sort
          served.each { |file| @writer.copy(File.join(@collection_files.root, file), file) }
          served
        end

        def write_index(served)
          return write_site_home(served) if @site

          documents = cover_documents.map do |file, title|
            { "href" => @addresses.url(file), "title" => title }
          end
          renderer = Html::BaseRenderer.new
          @writer.write("index.html",
                        renderer.render_liquid("_site_index.html.liquid",
                                               "title" => @title || "Documents",
                                               "documents" => documents,
                                               "files" => cover_files(served)))
        end

        # The front page of a configured site: the site's hero, sponsors and
        # navigation in the same theme as the pages. Without a site config the
        # plain document index above is kept.
        def write_site_home(served)
          renderer = Html::BaseRenderer.new
          @writer.write("index.html",
                        renderer.render_liquid("_site_home.html.liquid",
                                               site_home_assigns(served)))
        end

        def site_home_assigns(served)
          site = @site
          theme = @theme
          brand = site.brand
          hero = site.hero
          {
            "title" => site.title || @title || "Documents",
            "font_url" => theme&.font_url,
            "theme_css" => theme ? theme.to_css_root : "",
            "site_css" => Html::AssetPipeline.new.compile_css,
            "brand_name" => brand&.name,
            "brand_logo" => brand&.logo,
            "brand_href" => brand&.href || "index.html",
            "nav" => Array(site.nav).map { |link| { "label" => link.label, "href" => link.href } },
            "hero_eyebrow" => hero&.eyebrow,
            "hero_title" => hero&.title,
            "hero_subtitle" => hero&.subtitle,
            "sponsors" => Array(site.sponsors).map do |sponsor|
              { "name" => sponsor.name, "url" => sponsor.url, "logo" => sponsor.logo }
            end,
            "documents_heading" => site.documents_heading || "Documents",
            "documents" => cover_documents.map do |file, title|
              { "href" => @addresses.url(file), "title" => title }
            end,
            "files" => cover_files(served),
            "footer_text" => site.footer_text,
          }
        end

        # [page file, title] of each document, for the cover.
        def cover_documents
          @graph.roots.map { |root| [@addresses.file(root), document_title(root)] }
        end

        # Carried files by folder, for the cover.
        def cover_files(served)
          served.group_by { |file| file.split("/").first }.map do |folder, files|
            { "folder" => folder,
              "files" => files.map { |file| { "href" => @addresses.url(file), "name" => file.delete_prefix("#{folder}/") } } }
          end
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
          images = @placed_by_document[node.document_key] || []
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
              @placed[image] = placed_image(root, image)
            end
          end
          @placed_by_document = group_placed_images
        end

        def placed_image(root, image)
          { key: root.document_key,
            file: place_image(root.document_key, image) }
        end

        def group_placed_images
          @placed.each_with_object({}) do |(image, placed), groups|
            (groups[placed[:key]] ||= []) << image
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

        # A link to a page's fragment whose page, as written, has no such id.
        # Returns the missing links by their report entry, so the report and
        # the per-document counts read one pass over the resolver's links.
        def broken_fragment_entries
          @broken_fragment_entries ||= begin
            seen = {}
            @resolver.links.each do |link|
              next unless fragment_missing?(link)

              key = link.node.document_key
              seen["#{key}: #{link.target}"] ||= key
            end
            seen
          end
        end

        def broken_fragments
          broken_fragment_entries.keys
        end

        def broken_fragments_by_document
          @broken_fragments_by_document ||= broken_fragment_entries.values.tally
        end

        def fragment_missing?(link)
          return false unless link.target_node && link.fragment

          !@page_ids.fetch(@addresses.file(link.target_node), Set.new).include?(Metanorma::Utils.escape_html(link.fragment))
        end

        # Counts per document of the collection, by key.
        def per_document(pages)
          links_by_document = @resolver.links.group_by do |link|
            link.node.document_key
          end
          missing_by_document = missing_links_by_document
          broken_by_document = broken_fragments_by_document
          pages.group_by(&:document_key).to_h do |key, nodes|
            links = links_by_document.fetch(key, [])
            [key, document_report(nodes, links, missing_by_document[key],
                                  broken_by_document.fetch(key, 0))]
          end
        end

        def document_report(nodes, links, missing, broken_fragments)
          { pages: nodes.size,
            links: links.group_by(&:status).transform_values(&:count),
            missing: missing,
            broken_fragments: broken_fragments }
        end

        def missing_links_by_document
          @missing_links_by_document ||=
            missing_links.each_with_object(Hash.new(0)) do |link, counts|
              counts[link.node.document_key] += 1
            end
        end

        def missing_links
          @missing_links ||= @resolver.links.select do |link|
            link.status == :missing && @resolver.link_class(link) != "citation"
          end
        end

        def carried_broken(served)
          return [] unless @collection_files

          @collection_files.carried.grep(CollectionFiles::PAGE)
            .flat_map { |page| @collection_files.broken_in(page, served) }
        end

        def not_carried(served)
          return [] unless @collection_files

          members = @member_files.values.map do |file|
            Pathname.new(file).relative_path_from(Pathname.new(@collection_files.root)).to_s
          end
          @collection_files.left_behind(served, members)
        end

        def make_report(pages, served)
          Report.new(
            broken_fragments: broken_fragments,
            documents: per_document(pages),
            carried_files: @collection_files&.carried_counts || {},
            missing_files: @resolver.missing_files.uniq,
            unmapped_hotspots: @resolver.unmapped_hotspots.uniq,
            carried_broken_links: carried_broken(served),
            not_carried: not_carried(served),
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
