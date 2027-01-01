# frozen_string_literal: true

require_relative "model_tree"

module Metanorma
  module Document
    module Site
      # A snapshot of a collection's section hierarchy. Require this file and
      # pass DocumentCollection::Root plus {container_id => flavor_root}.
      # The neutral embedded Document::Root retains bibdata only; callers parse
      # member XML with the appropriate flavor before constructing the graph.
      class Graph
        include ModelAccess

        Node = Struct.new(:document_key, :anchor, :parent, :children,
                          :content_hash, :outgoing_links, :model, :kind,
                          :source_id, keyword_init: true)

        SECTIONS = %i[abstract foreword introduction acknowledgements
                      executivesummary content clause annex appendix terms
                      definitions references colophon indexsect subsections].freeze
        CONTAINERS = %i[preface sections bibliography].freeze
        LINKS = %i[xref fmt_xref link fmt_link eref fmt_eref location].freeze

        # roots are document nodes (parent=nil); nodes are section nodes in
        # depth-first source order, each with a section or document parent.
        attr_reader :roots, :nodes

        # hash_content: false leaves every node's content_hash nil. The hash
        # walks a section's whole subtree, which a site build never needs.
        def initialize(collection, documents:, hash_content: true)
          @hash_content = hash_content
          @roots = []
          @nodes = []
          @anchors = Hash.new(0)
          @section_counts = Hash.new(0)
          Array(collection.doc_container).each do |container|
            add_document(container.id, documents)
          end
        end

        private

        def add_document(key, documents)
          if key.to_s.empty? || roots.any? { |node| node.document_key == key }
            raise ArgumentError, "Document container IDs must be nonempty and unique"
          end

          model = documents.fetch(key)
          # Flavor document roots are not all subclasses of
          # Metanorma::Document::Root, so accept any model that has the
          # sections this graph walks.
          unless model.is_a?(Lutaml::Model::Serializable) && model.respond_to?(:bibdata)
            raise ArgumentError, "Expected a document model for #{key}"
          end

          root = make_node(model, key, :document, nil)
          roots << root
          walk_sections(model, root)
        end

        def walk_sections(model, parent)
          ModelTree.children(model).each do |name, child|
            if SECTIONS.include?(name)
              node = make_node(child, parent.document_key, name, parent)
              parent.children << node
              nodes << node
              walk_sections(child, node)
            elsif CONTAINERS.include?(name)
              walk_sections(child, parent)
            end
          end
        end

        def make_node(model, key, kind, parent)
          source_id = val(model, :id)
          @section_counts[key] += 1 if parent
          Node.new(document_key: key, kind: kind, model: model,
                   source_id: source_id, parent: parent, children: [],
                   anchor: anchor(key, source_id, parent),
                   content_hash: @hash_content ? ModelTree.content_hash(model) : nil,
                   outgoing_links: outgoing_links(model).uniq)
        end

        # Hex encodings keep arbitrary document keys and source IDs injective
        # and safe in HTML IDs. Separate namespaces prevent authored IDs from
        # colliding with document roots or deterministic id-less section IDs.
        def anchor(key, source_id, parent)
          prefix = "doc-#{key.unpack1('H*')}"
          suffix = if parent.nil?
                     "root"
                   elsif source_id.to_s.empty?
                     "section-#{@section_counts[key]}"
                   else
                     "id-#{source_id.unpack1('H*')}"
                   end
          base = "#{prefix}--#{suffix}"
          occurrence = @anchors[base] += 1
          occurrence == 1 ? base : "#{base}--#{occurrence}"
        end

        # Targets retain their authored spelling (including cross-document and
        # external targets). Resolution belongs to the site router. Links in
        # nested sections belong to those sections, not to every ancestor.
        def outgoing_links(model)
          ModelTree.children(model).flat_map do |name, child|
            next [] if SECTIONS.include?(name) || CONTAINERS.include?(name)

            target = link_target(name, child)
            [target, *outgoing_links(child)].compact
          end
        end

        def link_target(name, model)
          return unless LINKS.include?(name)

          target = val(model, :target) || val(model, :bibitemid)
          target unless target.to_s.empty?
        end
      end
    end
  end
end
