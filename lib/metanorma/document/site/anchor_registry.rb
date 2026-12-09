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

        Entry = Struct.new(:document_key, :id, :node, keyword_init: true)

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
          add(node, own)
          index_contents(node.model, node)
        end

        def index_document_content(root)
          ModelTree.container_content(root.model).each do |pair|
            child = pair.last
            id = val(child, :id)
            add(root, id) unless id.to_s.empty?
            index_contents(child, root)
          end
        end

        def index_contents(model, owner)
          ModelTree.children(model).each do |name, child|
            next if Graph::SECTIONS.include?(name) || Graph::CONTAINERS.include?(name)

            id = val(child, :id)
            add(owner, id) unless id.to_s.empty?
            index_contents(child, owner)
          end
        end

        def add(node, id)
          key = [node.document_key, id]
          if @entries.key?(key)
            @duplicates << { document: node.document_key, id: id }
          else
            @entries[key] = Entry.new(document_key: node.document_key,
                                      id: id, node: node)
          end
        end
      end
    end
  end
end
