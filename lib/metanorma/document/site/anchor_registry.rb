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
          @by_model = {}.compare_by_identity
          graph.nodes.each { |node| @by_model[node.model] = node }
          graph.roots.each { |root| walk_document(root) }
        end

        def lookup(document_key, id)
          @entries[[document_key, id]]
        end

        # The id a heading or element carries in its page.
        def fragment_for(node)
          node.source_id.to_s.empty? ? node.anchor : node.source_id
        end

        private

        # Content of the document's containers that is not a section belongs
        # to the document page; anything else outside them is not a page's.
        def walk_document(root)
          ModelTree.children(root.model).each do |name, child|
            if Graph::SECTIONS.include?(name)
              enter_section(@by_model.fetch(child))
            elsif Graph::CONTAINERS.include?(name)
              walk(child, root)
            end
          end
        end

        # One walk in source order, so the first occurrence wins whichever
        # page owns it. Ownership switches when the walk enters a section.
        def walk(model, owner)
          ModelTree.children(model).each do |name, child|
            if Graph::SECTIONS.include?(name)
              enter_section(@by_model.fetch(child))
            elsif Graph::CONTAINERS.include?(name)
              walk(child, owner)
            else
              add(owner, val(child, :id)) if owner && !val(child, :id).to_s.empty?
              walk_content(child, owner)
            end
          end
        end

        # Inside an element that is not a section nothing is a page of its
        # own (the graph never looks there), so ownership stays put.
        def walk_content(model, owner)
          ModelTree.children(model).each do |name, child|
            next if Graph::SECTIONS.include?(name) || Graph::CONTAINERS.include?(name)

            add(owner, val(child, :id)) if owner && !val(child, :id).to_s.empty?
            walk_content(child, owner)
          end
        end

        def enter_section(node)
          @generated << node if node.source_id.to_s.empty?
          add(node, fragment_for(node))
          walk(node.model, node)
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
