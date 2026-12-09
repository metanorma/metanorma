# frozen_string_literal: true

require_relative "anchor_registry"
require_relative "page_addresses"

module Metanorma
  module Document
    module Site
      # Turns a link target as authored ("scope", "other-doc#scope", a URL)
      # into a URL between built pages, and tallies what it saw for the build
      # report. A target that matches nothing is :missing and has no href; the
      # renderer writes its text without a link.
      class LinkResolver
        Link = Struct.new(:node, :target, :status, :href, :citation, keyword_init: true)
        SAFE_SCHEMES = %w[http https mailto].freeze
        EXTERNAL = /\A[a-z][a-z0-9+.-]*:/i

        # What one page uses while rendering.
        class PageLinks
          def initialize(resolver, node)
            @resolver = resolver
            @node = node
          end

          # citation: true marks a link written for a bibliography entry
          # (an eref), whose miss names a work outside the collection.
          def href_for(target, citation: false)
            @resolver.resolve(@node, target, citation: citation).href
          end

          # A link the author wrote with a plain target; one that is a
          # relative file path is counted, never rewritten.
          def source_link(target)
            @resolver.source_link(target)
          end

          # A citation is written as text; its target is only checked, and
          # only a miss is recorded.
          def cite(target)
            @resolver.cite(@node, target)
          end
        end

        attr_reader :registry, :addresses, :links

        def initialize(graph, registry: AnchorRegistry.new(graph),
                       addresses: PageAddresses.new(graph))
          @graph = graph
          @registry = registry
          @addresses = addresses
          @links = []
          @source_relative = []
        end

        def page_links(node)
          PageLinks.new(self, node)
        end

        # Every outgoing link of every section, resolved (T3).
        def extract
          @graph.nodes.flat_map do |node|
            node.outgoing_links.map { |target| resolve(node, target, record: false) }
          end
        end

        def resolve(node, target, record: true, citation: false)
          link = classify(node, target.to_s)
          link.citation = citation
          @links << link if record
          link
        end

        # Relative file links written by the source (not "#id", not a URL).
        # They are copied through as written, so they stay valid only if the
        # file sits beside the built site; the report counts them apart from
        # broken links.
        def source_link(target)
          target = target.to_s
          return if target.empty? || target.start_with?("#") || target.match?(EXTERNAL)

          @source_relative << target
        end

        def source_relative_count
          @source_relative.size
        end

        def cite(node, target)
          return if target.to_s.empty?

          link = resolve(node, target, record: false, citation: true)
          @links << link if link.status == :missing
        end

        def counts
          @links.group_by(&:status).transform_values(&:count)
        end

        # Missing targets by class: a citation-style target (an identifier
        # with spaces or a urn: prefix, which names a work outside the collection)
        # apart from an ordinary id, which is a defect.
        def missing_by_class
          misses = @links.select { |l| l.status == :missing }
            .group_by { |l| [l.node.document_key, l.target] }
          misses.values.map do |group|
            # A target missed as an ordinary reference anywhere is a defect,
            # even if a citation names it elsewhere.
            group.all? { |l| link_class(l) == "citation" } ? "citation" : "reference"
          end.tally
        end

        def link_class(link)
          link.citation ? "citation" : missing_class(link.target)
        end

        def missing_class(target)
          target.match?(/[[:space:]]|\Aurn:/i) ? "citation" : "reference"
        end

        def missing
          @links.select { |link| link.status == :missing }
            .map { |link| [link.node.document_key, link.target] }.uniq
        end

        private

        def classify(node, target)
          key, id = split(node, target)
          entry = @registry.lookup(key, id)
          if entry
            return build(node, target, status_for(node, key),
                         href(node, entry.node, entry.fragment))
          end

          doc = @graph.roots.find { |root| root.document_key == target }
          if doc
            return build(node, target, status_for(node, target),
                         href(node, doc, nil))
          end

          return build(node, target, :external, target) if safe_external?(target)

          build(node, target, :missing, nil)
        end

        # Only web and mail links leave the site; any other scheme
        # ("javascript:", "data:") is never written as a link.
        def safe_external?(target)
          target.match?(EXTERNAL) && SAFE_SCHEMES.include?(target[/\A[^:]+/].downcase)
        end

        def split(node, target)
          return [node.document_key, target] unless target.include?("#")

          key, id = target.split("#", 2)
          [key.empty? ? node.document_key : key, id]
        end

        def status_for(node, key)
          key == node.document_key ? :internal : :cross_document
        end

        def build(node, target, status, href)
          Link.new(node: node, target: target, status: status, href: href)
        end

        def href(from, to, id)
          path = to.equal?(from) ? "" : @addresses.relative(from, to)
          return path if id.nil?

          "#{path}##{id}"
        end
      end
    end
  end
end
