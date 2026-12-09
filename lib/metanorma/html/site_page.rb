# frozen_string_literal: true

require "metanorma/document/plain_text"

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
      Page = Struct.new(:node, :graph, :resolver, :home_href, keyword_init: true)

      attr_accessor :site_page

      def render(node, **opts)
        page = site_page
        return super unless page && !node.is_a?(String)

        if node.equal?(@document)
          "#{site_nav(page)}#{page_body(page)}#{footnotes_html}"
        elsif (other = sections_by_model(page)[node]) && !other.equal?(page.node)
          subpage_link(page, other)
        else
          super
        end
      end

      private

      def page_body(page)
        return render_section_page(page.node) unless page.node.parent.nil?

        cover = cover_html
        title = respond_to?(:render_doc_title) ? render_doc_title(@document) : ""
        "#{cover}#{title}#{container_content(page)}" \
          "#{section_list(page, reading_order(page.node.children))}"
      end

      # Content that sits directly in preface, sections or bibliography.
      def container_content(page)
        Metanorma::Document::Site::ModelTree.container_content(page.node.model)
          .map { |_, child| render(child) || "" }.join
      end

      # A flavor renderer that writes its own cover and boilerplate (the ISO
      # renderer's render_document) is asked for those two pieces; its
      # render_boilerplate takes the boilerplate, not the document.
      def cover_html
        if respond_to?(:render_boilerplate_section)
          "#{render_coverpage(@document)}#{render_boilerplate_section(@document)}"
        elsif respond_to?(:render_front_matter)
          render_front_matter(@document)
        else
          ""
        end
      end

      def render_section_page(node)
        # Render under the real dispatch, bypassing the document branch.
        html = render(node.model, level: 1)
        return html unless node.source_id.to_s.empty? && !node.model.class.attributes.key?(:id)

        # A section model without an id attribute is reached through its
        # generated anchor on a wrapper.
        %(<div id="#{escape_html(node.anchor)}">#{html}</div>)
      end

      def footnotes_html = render_footnotes_section || ""

      def sections_by_model(page)
        @sections_by_model ||= page.graph.nodes.to_h { |n| [n.model, n] }
          .compare_by_identity
      end

      def subpage_link(page, other)
        href = page.resolver.addresses.relative(page.node, other)
        %(<p class="site-subpage"><a href="#{escape_html(href)}">) \
          "#{escape_html(page_title(other))}</a></p>"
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
        root = node
        root = root.parent until root.parent.nil?
        addresses = page.resolver.addresses
        link = ->(n) { { "href" => addresses.relative(node, n), "title" => page_title(n) } }
        order = depth_first(root)
        at = order.index { |n| n.equal?(node) }
        render_liquid("_site_nav.html.liquid", {
                        "home_href" => relative_to_root(node),
                        "document_href" => addresses.relative(node, root),
                        "document_title" => page_title(root),
                        "parent" => node.parent && link.call(node.parent),
                        "prev" => at.positive? ? link.call(order[at - 1]) : nil,
                        "next" => order[at + 1] ? link.call(order[at + 1]) : nil,
                        "tree" => tree_items(order, node, link),
                      })
      end

      # Front matter, numbered clauses, annexes, then bibliography. Without a
      # recorded element order, a document's top-level sections come back in
      # attribute order, so the reading order is fixed here.
      def reading_order(nodes)
        rank = lambda do |n|
          case site_page.resolver.addresses.address(n).split("/")[2]
          when "clauses" then 1
          when "annexes" then 2
          when "bibliography" then 3
          else %i[colophon indexsect].include?(n.kind) ? 4 : 0
          end
        end
        nodes.each_with_index.sort_by { |n, i| [rank.call(n), i] }.map(&:first)
      end

      def depth_first(node)
        reading_order(node.children).flat_map { |child| [child, *depth_first(child)] }
          .then { |rest| node.parent.nil? ? [node, *rest] : rest }
      end

      def relative_to_root(node)
        depth = page_depth(node)
        "#{'../' * depth}index.html"
      end

      def page_depth(node)
        file = site_page.resolver.addresses.file(node)
        file.count("/")
      end

      def tree_items(order, node, link)
        order.map do |n|
          depth = 0
          up = n
          (depth += 1 and up = up.parent) while up.parent
          link.call(n).merge("depth" => depth, "current" => n.equal?(node))
        end
      end
    end
  end
end
