# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Summary of a structural ancestor carried in view entry context.
      class ContextNode < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :kind, :string
        attribute :title, :string
        attribute :address, :string
        attribute :anchor, :string

        yaml do
          map "id", to: :id
          map "kind", to: :kind
          map "title", to: :title
          map "address", to: :address
          map "anchor", to: :anchor
        end

        json do
          map "id", to: :id
          map "kind", to: :kind
          map "title", to: :title
          map "address", to: :address
          map "anchor", to: :anchor
        end
      end

      # A resolved outgoing relation from a view entry's node.
      class OutgoingLink < Lutaml::Model::Serializable
        include HashDefaults

        attribute :type, :string
        attribute :target, :string
        attribute :target_title, :string
        attribute :order, :integer
        attribute :role, :string
        hash_attribute :metadata

        yaml do
          map "type", to: :type
          map "target", to: :target
          map "target_title", to: :target_title
          map "order", to: :order
          map "role", to: :role
          map "metadata", to: :metadata
        end

        json do
          map "type", to: :type
          map "target", to: :target
          map "target_title", to: :target_title
          map "order", to: :order
          map "role", to: :role
          map "metadata", to: :metadata
        end
      end

      # A view entry: a node reference with derived context (ancestors,
      # breadcrumb, title, numbering, address, outgoing links). Entries refer
      # to the same node objects; they never slice or duplicate content.
      class Entry < Lutaml::Model::Serializable
        attribute :node, InformationNode
        attribute :title, :string
        attribute :address, :string
        attribute :anchor, :string
        attribute :numbering, :string
        attribute :level, :integer
        attribute :ancestors, ContextNode, collection: true,
                                           default: -> { [] }
        attribute :outgoing_links, OutgoingLink, collection: true,
                                                 default: -> { [] }

        yaml do
          map "node", to: :node
          map "title", to: :title
          map "address", to: :address
          map "anchor", to: :anchor
          map "numbering", to: :numbering
          map "level", to: :level
          map "ancestors", to: :ancestors
          map "outgoing_links", to: :outgoing_links
        end

        json do
          map "node", to: :node
          map "title", to: :title
          map "address", to: :address
          map "anchor", to: :anchor
          map "numbering", to: :numbering
          map "level", to: :level
          map "ancestors", to: :ancestors
          map "outgoing_links", to: :outgoing_links
        end

        def self.for_node(graph, node)
          ancestors = graph.ancestors_of(node).map do |ancestor|
            context_node_for(graph, ancestor)
          end
          links = graph.outgoing_relations(node).map do |relation|
            link_for(graph, relation)
          end
          new(
            node: node,
            title: node.title,
            address: graph.address_for(node),
            anchor: graph.anchor_for(node),
            numbering: graph.numbering_for(node),
            level: graph.level_of(node),
            ancestors: ancestors,
            outgoing_links: links,
          )
        end

        def self.context_node_for(graph, node)
          ContextNode.new(
            id: node.id,
            kind: node.kind,
            title: node.title,
            address: graph.address_for(node),
            anchor: graph.anchor_for(node),
          )
        end

        def self.link_for(graph, relation)
          target = graph.resolve(relation.to)
          OutgoingLink.new(
            type: relation.type,
            target: target ? target.id : relation.to,
            target_title: target&.title,
            order: relation.order,
            role: relation.role,
            metadata: relation.metadata || {},
          )
        end

        # Root-to-self context path.
        def breadcrumb
          ancestors + [context_node]
        end

        def context_node
          ContextNode.new(
            id: node&.id,
            kind: node&.kind,
            title: title || node&.title,
            address: address,
            anchor: anchor,
          )
        end
      end
    end
  end
end
