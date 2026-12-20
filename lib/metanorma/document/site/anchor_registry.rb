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
          @by_model = {}.compare_by_identity
          graph.nodes.each { |node| @by_model[node.model] = node }
          graph.roots.each { |root| walk_document(root) }
        end

        # Every anchor of one document, as id => Entry.
        def entries_of(document_key)
          @entries.each_value.select { |entry| entry.document_key == document_key }
            .to_h { |entry| [entry.id, entry] }
        end

        def lookup(document_key, id)
          @entries[[document_key, id]]
        end

        # A compiled collection appends one suffix to every id of a member
        # ("_iso10303-104") but leaves the hyperlinks inside its SVG
        # diagrams as authored. The entry of id plus that suffix, if any.
        def lookup_suffixed(document_key, id)
          suffix = id_suffix(document_key)
          return if suffix.nil? || id.end_with?(suffix)

          lookup(document_key, "#{id}#{suffix}")
        end

        # The longest "_..." tail shared by more than half of a document's
        # ids, or nil. It can hold underscores itself ("_a_member_name").
        def id_suffix(document_key)
          @id_suffixes ||= {}
          return @id_suffixes[document_key] if @id_suffixes.key?(document_key)

          ids = @entries.each_key.filter_map { |key, id| id if key == document_key }
          counts = Hash.new(0)
          ids.each { |id| tails(id).each { |tail| counts[tail] += 1 } }
          shared = counts.select { |_, count| count * 2 > ids.size }.keys
          @id_suffixes[document_key] = shared.max_by(&:length)
        end

        def tails(id)
          (1...id.length).filter_map { |at| id[at..] if id[at] == "_" }
        end
        private :tails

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
              index_element(owner, child)
              walk_content(child, owner)
            end
          end
        end

        # Inside an element that is not a section nothing is a page of its
        # own (the graph never looks there), so ownership stays put.
        def walk_content(model, owner)
          ModelTree.children(model).each do |name, child|
            next if Graph::SECTIONS.include?(name) || Graph::CONTAINERS.include?(name)

            index_element(owner, child)
            walk_content(child, owner)
          end
        end

        def enter_section(node)
          @generated << node if node.source_id.to_s.empty?
          own = fragment_for(node)
          add(node, own, own, node.kind.to_s)
          add_anchor(node, node.model, own)
          walk(node.model, node)
        end

        def index_element(owner, child)
          id = val(child, :id)
          return if owner.nil? || id.to_s.empty? || !id_attribute?(child)

          add(owner, id, id, element_class(child))
          add_anchor(owner, child, id)
        end

        # Cross-references in presentation XML name an element by its
        # "anchor", which can differ from its id (the id is what the page
        # carries, so links use it as the fragment).
        def add_anchor(owner, element, id)
          anchor = val(element, :anchor)
          return if anchor.to_s.empty? || anchor == id || id.to_s.empty?

          add(owner, anchor, id, element_class(element), alias_of: true)
        end

        # A relaton identifier keeps its text in :id (map_content); that is
        # a name for a work, not an anchor of the page.
        def id_attribute?(element)
          element.class.mappings_for(:xml).attributes.any? { |rule| rule.to == :id }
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
        def duplicate_class(_node, kind)
          return "citation" if kind.match?(/Bib|Citation/i)

          kind.to_s.empty? ? "other" : kind
        end
      end
    end
  end
end
