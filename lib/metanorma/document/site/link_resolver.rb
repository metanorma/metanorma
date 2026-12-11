# frozen_string_literal: true

require_relative "url_safety"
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

          # A relative file link that names another member of the collection
          # ("../other/document.html#id"): its Link, resolved to the member's
          # page (href nil when the fragment is missing), or nil for any
          # other target.
          def member_link(target)
            @resolver.member_link(@node, target)
          end

          # A citation is written as text; its target is only checked, and
          # only a miss is recorded.
          def cite(target)
            @resolver.cite(@node, target)
          end
        end

        attr_reader :registry, :addresses, :links

        def initialize(graph, registry: AnchorRegistry.new(graph),
                       addresses: PageAddresses.new(graph), members: {})
          @graph = graph
          @members = members
          @member_paths = member_paths(members)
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
          return if target.empty? || target.start_with?("#") || !UrlSafety.relative?(target)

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

        # members is {document key => path of its presentation XML}. A compiled
        # collection links its members by file path ("../a-2/document.html#id"),
        # so a relative target that names a member's file resolves like
        # "a-2#id" does.
        def member_link(node, target)
          return unless member_target(node, target.to_s)

          resolve(node, target)
        end

        private

        def member_paths(members)
          members.each_with_object({}) do |(key, file), paths|
            [file, file.sub(/\.presentation\.xml\z/, ".html"),
             file.sub(/\.presentation\.xml\z/, ".xml")].each { |path| paths[path] = key }
          end
        end

        # [member key, fragment] when target is a relative path to a member's
        # file (the member's own page, when there is no fragment), else nil.
        def member_target(node, target)
          path, fragment = target.split("#", 2)
          return if path.to_s.empty? || !UrlSafety.relative?(path) || !@members.key?(node.document_key)

          key = @member_paths[File.expand_path(path, File.dirname(@members.fetch(node.document_key)))]
          [key, fragment] if key
        end

        def classify(node, target)
          member = member_target(node, target)
          key, id = member || split(node, target)
          entry = id && @registry.lookup(key, id)
          if entry
            return build(node, target, status_for(node, key),
                         href(node, entry.node, entry.fragment))
          end

          doc_key = member ? key : target
          doc = id.nil? || !member ? @graph.roots.find { |root| root.document_key == doc_key } : nil
          if doc
            return build(node, target, status_for(node, doc_key),
                         href(node, doc, nil))
          end

          return build(node, target, :external, target) if safe_external?(target)

          build(node, target, :missing, nil)
        end

        # Only web and mail links leave the site; any other scheme
        # ("javascript:", "data:") is never written as a link.
        def safe_external?(target)
          UrlSafety.external?(target)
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
