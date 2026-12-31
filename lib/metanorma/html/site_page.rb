# frozen_string_literal: true

require_relative "../document/plain_text"

module Metanorma
  module Html
    # Mixed into one renderer instance to make it render a single page of a
    # multi-page site: the body of one section (its nested sections become
    # links to their own pages) or the document's own page (cover and the list
    # of its sections), with site navigation ahead of it. Everything else is
    # the renderer's normal pipeline, so a section's content is rendered
    # exactly as in the single-page output.
    module SitePage
      # Page = what the builder knows about the page being rendered.
      Page = Struct.new(:node, :graph, :resolver, :order, :home_href,
                        :nav_cache, :site, :sections_by_model,
                        keyword_init: true)

      # What the navigation of every page of one document tree shares: the
      # pages in reading order, each one's place in it, title and depth. None
      # of it depends on the page being rendered, so it is worked out once.
      Outline = Struct.new(:root, :pages, :positions, :titles, :depths, keyword_init: true)

      attr_accessor :site_page

      def render(node, **opts)
        page = site_page
        return super unless page && !node.is_a?(String)

        if node.equal?(@document)
          page.node.parent.nil? ? "#{site_nav_prefix(page)}#{super}" : section_page(page)
        elsif (other = sections_by_model(page)[node]) && !other.equal?(page.node)
          subpage_link(page, other)
        else
          super
        end
      end

      private

      # A configured site renders the navigation tree in the left sidebar
      # (see site_sidebar_html) instead of ahead of the page body.
      def site_nav_prefix(page)
        site_config ? "" : site_nav(page)
      end

      def site_config
        site_page&.site
      end

      def site_layout?
        !site_config.nil?
      end

      # In site mode the sidebar carries the site navigation tree; the
      # unconfigured site keeps the document's own contents.
      def site_sidebar_html
        site_config ? site_nav(site_page) : nil
      end

      def site_topbar_html
        config = site_config
        return nil unless config

        brand = config.brand
        render_liquid("_site_topbar.html.liquid", {
                        "brand_name" => brand&.name,
                        "brand_logo" => brand&.logo,
                        "brand_href" => site_href(brand&.href || "index.html"),
                        "nav" => Array(config.nav).map do |link|
                          { "label" => link.label, "href" => site_href(link.href) }
                        end,
                        "nav_label" => chrome_string("site_navigation", "Site"),
                      })
      end

      # The right-hand "on this page" rail: the headings of the page just
      # rendered, in document order.
      def site_right_rail_html
        return nil unless site_config

        entries = @toc_entries.select { |entry| entry[:level].to_i <= 3 }
        return nil if entries.empty?

        render_liquid("_site_right_rail.html.liquid", {
                        "heading" => chrome_string("on_this_page", "On this page"),
                        "entries" => entries.map do |entry|
                          { "id" => entry[:id], "level" => entry[:level], "text" => entry[:text] }
                        end,
                      })
      end

      # A site configuration link is written relative to the site root
      # ("index.html", "pdf-reference/clauses/1.html#scope"); make it
      # relative to the page being rendered so the site works from any folder.
      def site_href(target)
        target = target.to_s
        return target if target.empty? || target.match?(%r{\A(?:https?:|mailto:|#)})

        file, fragment = target.split("#", 2)
        base = site_page.resolver.addresses.file(site_page.node)
        href = site_page.resolver.addresses.url_between(base, file.delete_prefix("/"))
        fragment ? "#{href}##{fragment}" : href
      end

      # A section's page: its own content, then what the ordinary document
      # assembly ends with (the index of the terms met on this page, and the
      # footnotes). The document page is the ordinary assembly itself, with
      # each section replaced by a link to its page.
      def section_page(page)
        # Cover notes are shown on the document page, as in the single page.
        activate_front_matter_routing
        body = render_section_page(page.node)
        index = @index_term_collector.empty? ? "" : Component::IndexSection.new(self).render(@index_term_collector)
        "#{site_nav_prefix(page)}#{body}#{index}#{render_footnotes_section || ''}"
      end

      def render_section_page(node)
        # Render under the real dispatch, bypassing the document branch.
        html = render(node.model, level: 1)
        return html unless node.source_id.to_s.empty? && !node.model.class.attributes.key?(:id)

        # A section model without an id attribute is reached through its
        # generated anchor on a wrapper.
        %(<div id="#{escape_html(node.anchor)}">#{html}</div>)
      end

      def sections_by_model(page)
        # By identity: hashing a model hashes its whole subtree. The
        # builder precomputes the map once for all pages of the build.
        page.sections_by_model ||= page.graph.nodes
          .each_with_object({}.compare_by_identity) do |n, by_model|
            by_model[n.model] = n
          end
      end

      def subpage_link(page, other)
        href = page.resolver.addresses.relative(page.node, other)
        link = %(<p class="site-subpage"><a href="#{escape_html(href)}">) \
               "#{escape_html(page_title(other))}</a></p>"
        link + (page.node.parent.nil? ? section_list(page, reading_order(other.children)) : "")
      end

      def section_list(page, nodes)
        return "" if nodes.empty?

        items = nodes.map do |n|
          href = page.resolver.addresses.relative(page.node, n)
          %(<li><a href="#{escape_html(href)}">#{escape_html(page_title(n))}</a>) \
            "#{section_list(page, reading_order(n.children))}</li>"
        end
        %(<ul class="site-sections">#{items.join}</ul>)
      end

      def page_title(node)
        return document_title(node) if node.parent.nil?

        model = node.model
        text = [safe_attr(model, :fmt_title), safe_attr(model, :title)].filter_map do |t|
          Metanorma::Document::PlainText.call(Array(t).first).to_s.strip
        end.find { |s| !s.empty? }
        text || node.source_id || node.kind.to_s.capitalize
      end

      def document_title(root)
        bibdata = safe_attr(root.model, :bibdata)
        title = bibdata && extract_display_title(bibdata)
        title.to_s.empty? ? root.document_key : title.to_s
      end

      def site_nav(page)
        node = page.node
        outline = nav_outline(page)
        root = outline.root
        order = outline.pages
        addresses = page.resolver.addresses
        link = ->(n) { { "href" => addresses.relative(node, n), "title" => outline.titles[n] } }
        at = outline.positions[node]
        render_liquid("_site_nav.html.liquid", {
                        "home_href" => relative_to_root(node),
                        "document_href" => addresses.relative(node, root),
                        "document_title" => outline.titles[root],
                        "parent" => node.parent && link.call(node.parent),
                        "prev" => at.positive? ? link.call(order[at - 1]) : nil,
                        "next" => order[at + 1] ? link.call(order[at + 1]) : nil,
                        "tree" => order.map { |n| link.call(n).merge("depth" => outline.depths[n], "current" => n.equal?(node)) },
                      })
      end

      # The outline of the tree the page belongs to, kept for the pages that
      # follow it when the builder supplies a cache.
      def nav_outline(page)
        root = page.node
        root = root.parent until root.parent.nil?
        cache = page.nav_cache || {}.compare_by_identity
        cache[root] ||= build_outline(root)
      end

      def build_outline(root)
        pages = depth_first(root)
        outline = Outline.new(root: root, pages: pages, positions: {}.compare_by_identity,
                              titles: {}.compare_by_identity, depths: {}.compare_by_identity)
        pages.each_with_index do |n, i|
          outline.positions[n] = i
          outline.titles[n] = page_title(n)
          outline.depths[n] = depth_of(n)
        end
        outline
      end

      def depth_of(node)
        depth = 0
        depth += 1 while (node = node.parent)
        depth
      end

      def reading_order(nodes)
        site_page.order.sort(nodes)
      end

      def depth_first(node)
        reading_order(node.children).flat_map { |child| [child, *depth_first(child)] }
          .then { |rest| node.parent.nil? ? [node, *rest] : rest }
      end

      def relative_to_root(node)
        addresses = site_page.resolver.addresses
        addresses.url_between(addresses.file(node), "index.html")
      end
    end
  end
end
