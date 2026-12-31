module Metanorma
  module Utils
    # AnchorRanges provides efficient range checking for nodes based on
    # anchor positions in a document. It determines whether an arbitrary node
    # falls within the range # defined by two anchor points (A-B), where
    # the range includes node A through all descendants of node B.
    class AnchorRanges
      attr_reader :anchor_map

      # Initialize with a Nokogiri document
      # @param doc [Nokogiri::XML::Document] The document to process
      def initialize(doc)
        @anchor_map = build_anchor_id_map(doc)
        @anchor_to_ord = nil
        @anchor_to_last_ord = nil
        @id_to_ord = nil
      end

      # Get mapping of anchor to ord
      # @return [Hash] anchor => ord
      def anchor_to_ord
        @anchor_to_ord ||= build_anchor_to_ord
      end

      # Get mapping of anchor to last descendant ord
      # @return [Hash] anchor => last_ord
      def anchor_to_last_ord
        @anchor_to_last_ord ||= build_anchor_to_last_ord
      end

      # Get mapping of id to ord
      # @return [Hash] id => ord
      def id_to_ord
        @id_to_ord ||= build_id_to_ord
      end

      # Check if a node (by id or anchor) is within the range A-B
      # @param node_id_or_anchor [String] The id or anchor of the node to check
      # @param anchor_a [String] The anchor defining the start of the range
      # @param anchor_b [String] The anchor defining the end of the range
      # @return [Boolean] true if the node is within the range A-B
      def in_range?(node_id_or_anchor, anchor_a, anchor_b)
        node_ord = find_node_ord(node_id_or_anchor)
        return false if node_ord.nil?

        start_ord = anchor_to_ord[anchor_a]
        end_ord = anchor_to_last_ord[anchor_b]

        return false if start_ord.nil? || end_ord.nil?

        node_ord >= start_ord && node_ord <= end_ord
      end

      # Get the ordinal range for an anchor (start to last descendant)
      # @param anchor [String] The anchor to get the range for
      # @return [Range, nil] The range of ordinals, or nil if anchor not found
      def anchor_range(anchor)
        start_ord = anchor_to_ord[anchor]
        end_ord = anchor_to_last_ord[anchor]
        return nil if start_ord.nil? || end_ord.nil?

        (start_ord..end_ord)
      end

      private

      # Generate a map of all nodes with anchor or id attributes,
      # recording their linear order and the next non-descendant anchor
      # @return [Array<Hash>] Array of hashes with keys: :anchor, :id, :ord, :next_anchor
      def build_anchor_id_map(doc)
        root = doc.root or return []
        entries = []
        subtree_ends = []
        active = []
        visit_anchor_entries([[root, false]], entries, subtree_ends, active)
        entries.each_with_index do |entry, ord|
          next_ord = subtree_ends[ord] + 1
          entry[:next_anchor] = next_anchor(entries, next_ord)
        end
        entries
      end

      # One enter/exit pass over the document: closing an anchor-bearing
      # element records the last entry ordinal in its subtree.
      def visit_anchor_entries(stack, entries, subtree_ends, active)
        until stack.empty?
          node, exiting = stack.pop
          if exiting
            close_anchor_entry(node, entries, subtree_ends, active)
          else
            open_anchor_entry(node, entries, active)
            push_children(stack, node)
          end
        end
      end

      def open_anchor_entry(node, entries, active)
        node_has_anchor_attributes?(node) or return
        active << entries.length
        entries << { anchor: node["anchor"], id: node["id"],
                     ord: entries.length, next_anchor: nil }
      end

      def close_anchor_entry(node, entries, subtree_ends, active)
        node_has_anchor_attributes?(node) or return
        subtree_ends[active.pop] = entries.length - 1
      end

      def push_children(stack, node)
        stack << [node, true]
        node.element_children.reverse_each { |child| stack << [child, false] }
      end

      def node_has_anchor_attributes?(node)
        node["anchor"] || node["id"]
      end

      def next_anchor(entries, next_ord)
        next_ord < entries.length ? entries[next_ord][:anchor] : nil
      end

      def build_anchor_to_ord
        hash = {}
        @anchor_map.each do |entry|
          hash[entry[:anchor]] = entry[:ord] if entry[:anchor]
        end
        hash
      end

      def build_id_to_ord
        hash = {}
        @anchor_map.each do |entry|
          hash[entry[:id]] = entry[:ord] if entry[:id]
        end
        hash
      end

      def build_anchor_to_last_ord
        hash = {}
        @anchor_map.each do |entry|
          next unless entry[:anchor]

          # The last descendant is the ord right before the next_anchor
          # If there's no next_anchor, it's the last node in the map
          if entry[:next_anchor]
            next_ord = anchor_to_ord[entry[:next_anchor]]
            hash[entry[:anchor]] = next_ord - 1 if next_ord
          else
            # No next anchor means this extends to the end of the document
            hash[entry[:anchor]] = @anchor_map.last[:ord]
          end
        end
        hash
      end

      def find_node_ord(node_id_or_anchor)
        # Try as anchor first, then as id
        anchor_to_ord[node_id_or_anchor] || id_to_ord[node_id_or_anchor]
      end
    end
  end
end
