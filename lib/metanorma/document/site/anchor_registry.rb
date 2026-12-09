# frozen_string_literal: true

require_relative "graph"

module Metanorma
  module Document
    module Site
      # Which page owns each anchor of a collection. Sections own their own
      # id plus every figure, table, formula, bibliography entry and other
      # identified element they contain, except what sits in a nested section
      # (that section owns it). Keys are the document key plus the authored id,
      # so equal ids in two documents never collide.
      #
      # Inside one document the first anchor wins; later ones are listed in
      # #duplicates for the build report. A section without an id is indexed
      # under its generated anchor and listed in #generated.
      class AnchorRegistry
        include ModelAccess

        Entry = Struct.new(:document_key, :id, :node, :fragment, keyword_init: true)

        attr_reader :duplicates, :generated

        def initialize(graph)
          @entries = {}
          @duplicates = []
          @generated = []
          graph.roots.each { |root| index_document_content(root) }
          graph.nodes.each { |node| index_section(node) }
        end

        def lookup(document_key, id)
          @entries[[document_key, id]]
        end

        # The id a heading or element carries in its page.
        def fragment_for(node)
          node.source_id.to_s.empty? ? node.anchor : node.source_id
        end

        private

        def index_section(node)
          own = fragment_for(node)
          @generated << node if node.source_id.to_s.empty?
          add(node, own, own, node.kind.to_s)
          add_anchor(node, node.model, own)
          index_contents(node.model, node)
        end

        def index_document_content(root)
          ModelTree.container_content(root.model).each do |pair|
            child = pair.last
            id = val(child, :id)
            add(root, id, id, element_class(child)) unless id.to_s.empty?
            add_anchor(root, child, id)
            index_contents(child, root)
          end
        end

        def index_contents(model, owner)
          ModelTree.children(model).each do |name, child|
            next if Graph::SECTIONS.include?(name) || Graph::CONTAINERS.include?(name)

            id = val(child, :id)
            add(owner, id, id, element_class(child)) unless id.to_s.empty?
            add_anchor(owner, child, id)
            index_contents(child, owner)
          end
        end

        # Cross-references in presentation XML name an element by its
        # "anchor", which can differ from its id (the id is what the page
        # carries, so links use it as the fragment).
        def add_anchor(owner, element, id)
          anchor = val(element, :anchor)
          return if anchor.to_s.empty? || anchor == id || id.to_s.empty?

          add(owner, anchor, id, element_class(element), alias_of: true)
        end

        def element_class(element)
          element.class.name.to_s.split("::").last
        end

        def add(node, id, fragment, kind, alias_of: false)
          key = [node.document_key, id]
          if @entries.key?(key)
            return if alias_of && @entries[key].fragment == fragment

            @duplicates << { document: node.document_key, id: id,
                             class: duplicate_class(node, kind) }
          else
            @entries[key] = Entry.new(document_key: node.document_key,
                                      id: id, node: node, fragment: fragment)
          end
        end

        # Bibliography entries repeat their ids by design (one per citation
        # form); everything else is a real authoring clash.
        def duplicate_class(node, kind)
          return "citation" if node.kind == :references && kind !~ /Section|References/i
          return "citation" if kind.match?(/Bib|Citation/i)

          kind.to_s.empty? ? "other" : kind
        end
      end
    end
  end
end
