# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Typed information graph: nodes addressed by stable identity and
      # directed, typed relations between them. Provides identity lookup,
      # structural traversal, validation diagnostics, and identity-keyed
      # merge with provenance and conflict rules.
      class Graph < Lutaml::Model::Serializable
        include HashDefaults

        attribute :schema_version, :string, default: "1"
        attribute :nodes, InformationNode, collection: true,
                                           default: -> { [] }
        attribute :relations, Relation, collection: true, default: -> { [] }
        hash_attribute :metadata

        yaml do
          map "schema_version", to: :schema_version
          map "nodes", to: :nodes
          map "relations", to: :relations
          map "metadata", to: :metadata
        end

        json do
          map "schema_version", to: :schema_version
          map "nodes", to: :nodes
          map "relations", to: :relations
          map "metadata", to: :metadata
        end

        def self.slug(text)
          text.to_s.downcase.gsub(/[^a-z0-9]+/, "-")
            .gsub(/\A-+/, "").gsub(/-+\z/, "")
        end

        def add_node(node)
          nodes << node
          invalidate_indexes
          self
        end

        def add_relation(relation)
          relations << relation
          invalidate_indexes
          self
        end

        def node_by_id(id, scope: nil)
          ensure_indexes
          candidates = @nodes_by_id[id.to_s] || []
          return candidates.first if scope.nil?

          candidates.find { |node| scope.in_scope?(node) }
        end

        # Every node matching a local id, canonical identity, or alias.
        def resolve_all(reference, scope: nil)
          return [] if reference.nil?

          ref = reference.to_s
          return [] if ref.empty?

          ensure_indexes
          candidates = @reference_index[ref] || []
          return candidates if scope.nil?

          candidates.select { |node| scope.in_scope?(node) }
        end

        # Resolve a reference to a single node; variants can be disambiguated
        # with +variant+ (a Variant or a hash of variant fields).
        def resolve(reference, variant: nil, scope: nil)
          candidates = resolve_all(reference, scope: scope)
          return nil if candidates.empty?

          if variant
            candidates = candidates.select do |node|
              Variant.matches?(node.variant, variant)
            end
          end
          candidates.length == 1 ? candidates.first : nil
        end

        def find_node(reference, variant: nil, scope: nil)
          resolve(reference, variant: variant, scope: scope)
        end

        def nodes_with_identity(identity, scope: nil)
          canonical = identity.is_a?(Identity) ? identity.canonical : identity
          canonical = canonical.to_s
          return [] if canonical.empty?

          list = scope ? scope.nodes : nodes
          list.select { |node| node.canonical_id.to_s == canonical }
        end

        def nodes_of_kind(kind, scope: nil)
          list = scope ? scope.nodes : nodes
          list.select { |node| node.kind.to_s == kind.to_s }
        end

        def same_node?(first, second)
          return false if first.nil? || second.nil?
          return true if first.equal?(second)

          first.id.to_s == second.id.to_s &&
            first.canonical_id.to_s == second.canonical_id.to_s &&
            first.variant_key == second.variant_key
        end

        def structural_parent_relation(node, scope: nil)
          if scope.nil?
            ensure_indexes
            return @structural_parent_relation_cache[node] if
              @structural_parent_relation_cache.key?(node)

            result = compute_structural_parent_relation(node, nil)
            @structural_parent_relation_cache[node] = result
            result
          else
            compute_structural_parent_relation(node, scope)
          end
        end

        def compute_structural_parent_relation(node, scope)
          entries = incoming_relation_entries(node)
          incoming = entries.select do |relation, _index|
            relation.structural? &&
              scope_relation_endpoint?(relation.from, scope) &&
              (scope.nil? || scope.in_scope?(node))
          end
          incoming.min_by { |relation, index| [order_value(relation), index] }
            &.first
        end

        def structural_parent(node, scope: nil)
          if scope.nil?
            ensure_indexes
            return @structural_parent_cache[node] if
              @structural_parent_cache.key?(node)

            relation = structural_parent_relation(node)
            result = relation ? resolve_for_context(relation.from, node) : nil
            @structural_parent_cache[node] = result
            result
          else
            relation = structural_parent_relation(node, scope: scope)
            return nil unless relation

            resolve_for_context(relation.from, node, scope: scope)
          end
        end

        def structural_children(node, scope: nil)
          if scope.nil?
            ensure_indexes
            return @structural_children_cache[node] if
              @structural_children_cache.key?(node)

            result = compute_structural_children(node, nil)
            @structural_children_cache[node] = result
            result
          else
            compute_structural_children(node, scope)
          end
        end

        def compute_structural_children(node, scope)
          outgoing = outgoing_relation_entries(node).select do |relation, _index|
            relation.structural? &&
              (scope.nil? || (scope.in_scope?(node) &&
                scope_relation_endpoint?(relation.to, scope)))
          end
          outgoing.sort_by { |relation, index| [order_value(relation), index] }
            .filter_map do |relation, _index|
              resolve_for_context(relation.to, node, scope: scope)
            end
            .uniq { |child| node_key(child) }
        end

        def structural_roots(scope: nil)
          list = scope ? scope.nodes : nodes
          list.reject do |node|
            incoming_relation_entries(node).any? do |relation, _index|
              relation.structural? &&
                scope_relation_endpoint?(relation.from, scope)
            end
          end
        end

        def ancestors_of(node, scope: nil)
          if scope.nil?
            ensure_indexes
            return @ancestors_cache[node] if @ancestors_cache.key?(node)

            result = compute_ancestors_of(node, nil)
            @ancestors_cache[node] = result
            result
          else
            compute_ancestors_of(node, scope)
          end
        end

        def compute_ancestors_of(node, scope)
          chain = []
          visited = {}
          current = node
          loop do
            visited[node_key(current)] = true
            parent = structural_parent(current, scope: scope)
            break if parent.nil?

            key = node_key(parent)
            break if visited[key]

            chain.unshift(parent)
            current = parent
          end
          chain
        end

        def structural_root(node, scope: nil)
          if scope.nil?
            ensure_indexes
            return @structural_root_cache[node] if
              @structural_root_cache.key?(node)

            result = ancestors_of(node).first || node
            @structural_root_cache[node] = result
            result
          else
            ancestors_of(node, scope: scope).first || node
          end
        end

        def level_of(node, scope: nil)
          if scope.nil?
            ensure_indexes
            return @level_cache[node] if @level_cache.key?(node)

            result = ancestors_of(node).length
            @level_cache[node] = result
            result
          else
            ancestors_of(node, scope: scope).length
          end
        end

        def numbering_for(node, scope: nil)
          if scope.nil?
            ensure_indexes
            return @numbering_cache[node] if @numbering_cache.key?(node)

            result = compute_numbering(node, nil)
            @numbering_cache[node] = result
            result
          else
            compute_numbering(node, scope)
          end
        end

        def compute_numbering(node, scope)
          segments = []
          visited = {}
          current = node
          loop do
            key = node_key(current)
            break if visited[key]

            visited[key] = true
            relation = structural_parent_relation(current, scope: scope)
            break if relation.nil?

            parent = resolve_for_context(relation.from, current, scope: scope)
            break if parent.nil?

            segment = relation.order
            if segment.nil?
              siblings = structural_children(parent, scope: scope)
              index = siblings.index do |sibling|
                same_node?(sibling, current)
              end
              break if index.nil?

              segment = index + 1
            end

            segments.unshift(segment)
            current = parent
          end
          return nil if segments.empty?

          segments.join(".")
        end

        def anchor_for(node)
          id = node&.id.to_s
          return id unless id.empty?

          slug = self.class.slug(node&.canonical_id.to_s)
          slug.empty? ? "node" : slug
        end

        # Anchor-style address: the structural root's canonical identity (or
        # anchor) plus the node's anchor as a fragment.
        def address_for(node, scope: nil)
          if scope.nil?
            ensure_indexes
            return @address_cache[node] if @address_cache.key?(node)

            result = compute_address_for(node, nil)
            @address_cache[node] = result
            result
          else
            compute_address_for(node, scope)
          end
        end

        def compute_address_for(node, scope)
          root = structural_root(node, scope: scope)
          base = root.identity&.canonical.to_s
          base = anchor_for(root) if base.empty?
          return base if same_node?(root, node)

          "#{base}##{anchor_for(node)}"
        end

        def outgoing_relations(node, scope: nil)
          if scope.nil?
            ensure_indexes
            return @outgoing_relations_cache[node] if
              @outgoing_relations_cache.key?(node)

            result = compute_outgoing_relations(node, nil)
            @outgoing_relations_cache[node] = result
            result
          else
            compute_outgoing_relations(node, scope)
          end
        end

        def compute_outgoing_relations(node, scope)
          outgoing_relation_entries(node).filter_map do |relation, _index|
            next if scope && !(scope.in_scope?(node) &&
              scope_relation_endpoint?(relation.to, scope))

            relation
          end
        end

        def validate
          if validation_cache_current?
            return @validation_cache[1]
          end

          diagnostics = []
          validate_node_identities(diagnostics)
          validate_aliases(diagnostics)
          validate_relations(diagnostics)
          validate_structural_cycles(diagnostics)
          result = ValidationResult.new(diagnostics: diagnostics)
          @validation_cache = [validation_signature, result]
          result
        end

        def validation_cache_current?
          return false unless @validation_cache

          signature = @validation_cache[0]
          signature[0] == nodes.length &&
            signature[1].equal?(nodes.first) &&
            signature[2].equal?(nodes.last) &&
            signature[3] == relations.length &&
            signature[4].equal?(relations.first) &&
            signature[5].equal?(relations.last)
        end

        def validation_signature
          [
            nodes.length, nodes.first, nodes.last,
            relations.length, relations.first, relations.last
          ]
        end

        # Identity-keyed merge. Compatible nodes (same identity and variant,
        # matching or unknown content hashes) combine aliases, provenance
        # and metadata; conflicting content without a distinct variant emits
        # a conflicting_content diagnostic.
        def merge(other)
          merged_nodes = nodes.dup
          diagnostics = []
          (other.nodes || []).each do |incoming|
            merge_incoming_node(merged_nodes, incoming, diagnostics)
          end
          merged_relations = merged_relations_with(relations, other.relations)
          merged = self.class.new(
            schema_version: schema_version || other.schema_version,
            nodes: merged_nodes,
            relations: merged_relations,
            metadata: (other.metadata || {}).merge(metadata || {}),
          )
          diagnostics.concat(merged.validate.diagnostics)
          MergeResult.new(graph: merged, diagnostics: diagnostics)
        end

        def merge!(other)
          result = merge(other)
          self.nodes = result.graph.nodes
          self.relations = result.graph.relations
          self.metadata = result.graph.metadata
          invalidate_indexes
          self
        end

        private

        def order_value(relation)
          relation.order.nil? ? Float::INFINITY : relation.order
        end

        def endpoint_matches?(reference, node)
          node.matches_reference?(reference)
        end

        # -- reference and relation indexes --------------------------------
        #
        # Lookups and traversal are hot paths: validation walks every
        # relation endpoint and site builds resolve links per entry. The
        # indexes are derived lazily from the current nodes/relations and
        # rebuilt whenever the graph arrays are replaced or extended.

        def invalidate_indexes
          @reference_index = nil
          @nodes_by_id = nil
          @outgoing_index = nil
          @incoming_index = nil
          @validation_cache = nil
          @structural_parent_relation_cache = nil
          @structural_parent_cache = nil
          @structural_children_cache = nil
          @ancestors_cache = nil
          @structural_root_cache = nil
          @level_cache = nil
          @numbering_cache = nil
          @address_cache = nil
          @outgoing_relations_cache = nil
        end

        def indexes_current?
          @reference_index &&
            @reference_index_node_count == nodes.length &&
            @reference_index_first.equal?(nodes.first) &&
            @reference_index_last.equal?(nodes.last) &&
            @outgoing_index && @incoming_index &&
            @relation_index_count == relations.length &&
            @relation_index_first.equal?(relations.first) &&
            @relation_index_last.equal?(relations.last)
        end

        def ensure_indexes
          return if indexes_current?

          build_indexes
        end

        def build_indexes
          build_reference_index
          build_relation_indexes
          reset_traversal_caches
          @reference_index_node_count = nodes.length
          @reference_index_first = nodes.first
          @reference_index_last = nodes.last
          @relation_index_count = relations.length
          @relation_index_first = relations.first
          @relation_index_last = relations.last
        end

        def reset_traversal_caches
          @structural_parent_relation_cache = {}.compare_by_identity
          @structural_parent_cache = {}.compare_by_identity
          @structural_children_cache = {}.compare_by_identity
          @ancestors_cache = {}.compare_by_identity
          @structural_root_cache = {}.compare_by_identity
          @level_cache = {}.compare_by_identity
          @numbering_cache = {}.compare_by_identity
          @address_cache = {}.compare_by_identity
          @outgoing_relations_cache = {}.compare_by_identity
        end

        def build_reference_index
          @reference_index = {}
          @nodes_by_id = {}
          nodes.each do |node|
            node.references.each do |reference|
              ref = reference.to_s
              next if ref.empty?

              list = (@reference_index[ref] ||= [])
              list << node unless list.last.equal?(node)
            end
            id = node.id.to_s
            next if id.empty?

            (@nodes_by_id[id] ||= []) << node
          end
          @reference_index.each_value(&:freeze)
          @nodes_by_id.each_value(&:freeze)
        end

        def build_relation_indexes
          @outgoing_index = Hash.new { |hash, key| hash[key] = [] }
          @outgoing_index.compare_by_identity
          @incoming_index = Hash.new { |hash, key| hash[key] = [] }
          @incoming_index.compare_by_identity
          relations.each_with_index do |relation, index|
            @reference_index.fetch(relation.from.to_s, []).each do |node|
              @outgoing_index[node] << [relation, index]
            end
            @reference_index.fetch(relation.to.to_s, []).each do |node|
              @incoming_index[node] << [relation, index]
            end
          end
        end

        def incoming_relation_entries(node)
          ensure_indexes
          @incoming_index[node] || []
        end

        def outgoing_relation_entries(node)
          ensure_indexes
          @outgoing_index[node] || []
        end

        def scope_relation_endpoint?(reference, scope)
          return true if scope.nil?

          !resolve_all(reference, scope: scope).empty?
        end

        def resolve_for_context(reference, context_node, scope: nil)
          candidates = resolve_all(reference, scope: scope)
          return nil if candidates.empty?
          return candidates.first unless context_node

          candidates.find do |candidate|
            candidate.variant_key == context_node.variant_key
          end || candidates.first
        end

        def node_key(node)
          [node.id.to_s, node.canonical_id.to_s, node.variant_key]
        end

        def diagnostic(code, message, subject, details = {})
          Diagnostic.new(code: code, severity: "error", message: message,
                         subject: subject, details: details)
        end

        def validate_node_identities(diagnostics)
          id_groups = Hash.new { |hash, key| hash[key] = [] }
          nodes.each do |node|
            id = node.id.to_s
            if id.empty?
              diagnostics << diagnostic("missing_node_id", "Node has no id",
                                        node.title.to_s)
            else
              id_groups[id] << node
            end
            next unless node.identity&.canonical.to_s.empty?

            diagnostics << diagnostic(
              "missing_identity",
              "Node '#{node.id}' has no canonical identity",
              id,
            )
          end
          id_groups.each do |id, group|
            next if group.length < 2

            diagnostics << diagnostic(
              "duplicate_id", "Duplicate node id '#{id}'", id,
              { "node_ids" => group.map(&:id) }
            )
          end
          validate_duplicate_identities(diagnostics)
        end

        def validate_duplicate_identities(diagnostics)
          groups = nodes.reject { |node| node.canonical_id.to_s.empty? }
            .group_by do |node|
            [node.canonical_id, node.variant_key]
          end
          groups.each do |(canonical, variant_key), group|
            next if group.length < 2

            diagnostics << diagnostic(
              "duplicate_identity",
              "Duplicate identity '#{canonical}'",
              canonical,
              {
                "node_ids" => group.map(&:id),
                "variant" => variant_key.reject(&:empty?),
              },
            )
          end
        end

        def validate_aliases(diagnostics)
          canonical_owners = {}
          id_owners = {}
          nodes.each do |node|
            canonical = node.canonical_id.to_s
            canonical_owners[canonical] ||= node unless canonical.empty?
            id = node.id.to_s
            id_owners[id] ||= node unless id.empty?
          end
          claims = Hash.new { |hash, key| hash[key] = [] }
          seen = {}
          nodes.each do |node|
            collect_alias_claims(node, canonical_owners, id_owners, claims,
                                 diagnostics, seen)
          end
          report_shared_aliases(claims, diagnostics, seen)
        end

        def collect_alias_claims(node, canonical_owners, id_owners, claims,
                                 diagnostics, seen)
          canonical = node.canonical_id.to_s
          return if canonical.empty?

          node.aliases.each do |name|
            next if name.to_s.empty? || name == canonical

            claims[name] << canonical
            owner = canonical_owners[name]
            if owner && owner.canonical_id.to_s != canonical
              add_conflict_once(diagnostics, seen, "canonical", name,
                                canonical, owner.canonical_id.to_s)
            end
            id_owner = id_owners[name]
            if id_owner && id_owner.canonical_id.to_s != canonical
              add_conflict_once(diagnostics, seen, "node_id", name, canonical,
                                id_owner.canonical_id.to_s)
            end
          end
        end

        def report_shared_aliases(claims, diagnostics, seen)
          claims.each do |name, canonicals|
            unique = canonicals.uniq.sort
            next if unique.length < 2

            add_conflict_once(
              diagnostics, seen, "identity", name, unique.join(","), nil,
              { "alias" => name, "canonicals" => unique }
            )
          end
        end

        def add_conflict_once(diagnostics, seen, kind, name, canonical, other,
                              extra = nil)
          key = [kind, name, canonical, other]
          return if seen[key]

          seen[key] = true
          details = {
            "conflict" => kind,
            "alias" => name,
            "canonical" => canonical,
          }
          details["conflicting_canonical"] = other if other
          details.merge!(extra) if extra
          diagnostics << diagnostic(
            "conflicting_alias",
            conflicting_alias_message(name, kind),
            name,
            details,
          )
        end

        def conflicting_alias_message(name, kind)
          target = case kind
                   when "canonical" then "canonical identity"
                   when "node_id" then "node id"
                   else "another identity"
                   end
          "Alias '#{name}' conflicts with #{target}"
        end

        def validate_relations(diagnostics)
          relations.each_with_index do |relation, index|
            if relation.type.to_s.empty?
              diagnostics << diagnostic(
                "invalid_relation",
                "Relation at index #{index} has no type",
                index.to_s,
                { "index" => index },
              )
            end
            validate_relation_endpoint(diagnostics, relation, index, "from")
            validate_relation_endpoint(diagnostics, relation, index, "to")
          end
        end

        def validate_relation_endpoint(diagnostics, relation, index, side)
          reference = relation.public_send(side)
          return unless resolve_all(reference).empty?

          diagnostics << diagnostic(
            "unresolved_relation_target",
            "Relation '#{relation.type}' has unresolved #{side} '#{reference}'",
            reference.to_s,
            {
              "index" => index,
              "type" => relation.type.to_s,
              "endpoint" => side,
              "reference" => reference.to_s,
            },
          )
        end

        def validate_structural_cycles(diagnostics)
          adjacency = structural_adjacency
          state = {}.compare_by_identity
          stack = []
          seen_cycles = {}
          visitor = lambda do |node|
            state[node] = :visiting
            stack << node
            (adjacency[node] || []).each do |target|
              case state[target]
              when :visiting
                record_cycle(diagnostics, seen_cycles, stack, target)
              when nil
                visitor.call(target)
              end
            end
            stack.pop
            state[node] = :visited
          end
          nodes.each do |node|
            visitor.call(node) unless state[node]
          end
        end

        def structural_adjacency
          adjacency = Hash.new { |hash, key| hash[key] = [] }
          adjacency.compare_by_identity
          nodes.each { |node| adjacency[node] }
          relations.each do |relation|
            next unless relation.structural?

            add_structural_edges(adjacency, relation)
          end
          adjacency
        end

        def add_structural_edges(adjacency, relation)
          froms = resolve_all(relation.from)
          tos = resolve_all(relation.to)
          froms.each do |from|
            tos.each do |target|
              next if adjacency[from].any? do |existing|
                existing.equal?(target)
              end

              adjacency[from] << target
            end
          end
        end

        def record_cycle(diagnostics, seen_cycles, stack, target)
          start_index = stack.index { |node| node.equal?(target) }
          return if start_index.nil?

          cycle = stack[start_index..] + [target]
          key = canonical_cycle_key(cycle)
          return if seen_cycles[key]

          seen_cycles[key] = true
          ids = cycle.map { |node| display_id(node) }
          diagnostics << diagnostic(
            "structural_cycle",
            "Structural cycle: #{ids.join(' -> ')}",
            ids.first.to_s,
            { "cycle" => ids },
          )
        end

        def display_id(node)
          id = node.id.to_s
          id.empty? ? node.canonical_id.to_s : id
        end

        def canonical_cycle_key(cycle)
          keys = cycle[0...-1].map { |node| node_key(node) }
          return [] if keys.empty?

          min_index = keys.each_with_index.min_by do |key, _index|
            key.join(" ")
          end.last
          keys.rotate(min_index)
        end

        def merge_incoming_node(merged_nodes, incoming, diagnostics)
          target_index = find_merge_target_index(merged_nodes, incoming)
          if target_index.nil?
            merged_nodes << incoming
            return
          end

          existing = merged_nodes[target_index]
          check_content_conflict(diagnostics, existing, incoming)
          merged_nodes[target_index] = combine_nodes(existing, incoming)
        end

        def find_merge_target_index(merged_nodes, incoming)
          canonical = incoming.canonical_id.to_s
          candidates = merged_nodes.each_index.select do |index|
            merged_nodes[index].variant_key == incoming.variant_key
          end
          exact = candidates.find do |index|
            !canonical.empty? &&
              merged_nodes[index].canonical_id.to_s == canonical
          end
          return exact unless exact.nil?

          candidates.find do |index|
            alias_linked?(merged_nodes[index], incoming)
          end
        end

        def alias_linked?(existing, incoming)
          existing_canonical = existing.canonical_id.to_s
          incoming_canonical = incoming.canonical_id.to_s
          return false if existing_canonical.empty? || incoming_canonical.empty?
          return true if existing.aliases.include?(incoming_canonical)
          return true if incoming.aliases.include?(existing_canonical)

          false
        end

        def check_content_conflict(diagnostics, existing, incoming)
          left = existing.content_hash.to_s
          right = incoming.content_hash.to_s
          return if left.empty? || right.empty? || left == right

          diagnostics << diagnostic(
            "conflicting_content",
            "Conflicting content for identity '#{existing.canonical_id}'",
            existing.canonical_id.to_s,
            {
              "node_ids" => [existing.id, incoming.id].compact.map(&:to_s),
              "content_hashes" => [left, right],
              "source_bindings" => bindings_payload(existing, incoming),
            },
          )
        end

        def bindings_payload(existing, incoming)
          bindings = existing.source_bindings + incoming.source_bindings
          bindings.map do |binding|
            {
              "adapter" => binding.adapter.to_s,
              "root" => binding.root.to_s,
              "path" => binding.path.to_s,
              "locator" => binding.locator.to_s,
            }
          end
        end

        def combine_nodes(existing, incoming)
          canonical = existing.canonical_id.to_s
          canonical = incoming.canonical_id.to_s if canonical.empty?
          aliases = [
            *existing.aliases, *incoming.aliases,
            existing.canonical_id.to_s, incoming.canonical_id.to_s
          ].reject { |name| name.empty? || name == canonical }
          identity = Identity.new(
            canonical: canonical,
            aliases: aliases.uniq,
            content_hash: existing.content_hash || incoming.content_hash,
          )
          InformationNode.new(
            id: existing.id.to_s.empty? ? incoming.id : existing.id,
            kind: existing.kind.to_s.empty? ? incoming.kind : existing.kind,
            title: existing.title.to_s.empty? ? incoming.title : existing.title,
            identity: identity,
            variant: existing.variant || incoming.variant,
            source_bindings: combine_bindings(existing.source_bindings,
                                              incoming.source_bindings),
            payload: existing.payload || incoming.payload,
            metadata: (incoming.metadata || {}).merge(existing.metadata || {}),
          )
        end

        def combine_bindings(existing, incoming)
          combined = []
          (existing + incoming).each do |binding|
            next if combined.any? { |other| other.key == binding.key }

            combined << binding
          end
          combined
        end

        def merged_relations_with(existing, incoming)
          merged = existing.dup
          (incoming || []).each do |relation|
            next if merged.any? do |other|
              other.merge_key == relation.merge_key
            end

            merged << relation
          end
          merged
        end
      end
    end
  end
end
