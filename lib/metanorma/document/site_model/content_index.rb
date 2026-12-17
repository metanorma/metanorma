# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Builds the target -> route/anchor index used to resolve links inside
      # rendered document content. Entry roots take precedence over elements
      # nested in another entry's subtree, and document keys qualify targets
      # shared between documents.
      class ContentIndex
        attr_reader :targets

        def initialize(entries, resolutions)
          @entries = entries
          @resolutions = resolutions
          @targets = {}
          @entry_models = {}.compare_by_identity
          resolutions.each_value do |resolution|
            @entry_models[resolution.model] = true if resolution.model
          end
          index_entry_roots
          index_nested_elements
        end

        private

        def index_entry_roots
          @entries.each do |entry|
            resolution = @resolutions[entry.id]
            next if resolution.nil? || resolution.model.nil?

            fragment = root_fragment(resolution)
            href = fragment ? "#{entry.route}##{fragment}" : entry.route
            entry_keys(entry, resolution, fragment).each do |key|
              @targets[key] ||= href
            end
          end
        end

        def entry_keys(entry, resolution, fragment)
          keys = [entry.id, entry.anchor, entry.canonical_identity,
                  entry.payload&.ref].compact.map(&:to_s)
          keys.concat(model_keys(resolution.model))
          doc_key = resolution.doc_key.to_s
          return keys if doc_key.empty?

          keys << doc_key if fragment.nil?
          qualified = fragment ? "#{doc_key}##{fragment}" : doc_key
          keys << qualified
          keys.concat(keys.map { |key| "#{doc_key}##{key}" })
          keys.reject(&:empty?).uniq
        end

        def model_keys(model)
          [ModelWalker.attribute(model, :id),
           ModelWalker.attribute(model, :anchor)].compact.map(&:to_s)
        end

        def root_fragment(resolution)
          model = resolution.model
          return nil if ModelWalker.root_model?(model)

          ModelWalker.attribute(model, :id) ||
            ModelWalker.attribute(model, :anchor) ||
            root_entry_fragment(model, resolution)
        end

        def root_entry_fragment(_model, resolution)
          resolution.source_ref.to_s.split("#", 2)[1]
        end

        def index_nested_elements
          @entries.each do |entry|
            resolution = @resolutions[entry.id]
            next if resolution.nil? || resolution.model.nil?

            root = resolution.model
            walk_nested(root, entry, resolution, root, {}.compare_by_identity)
          end
        end

        def walk_nested(node, entry, resolution, root, seen)
          return unless node.is_a?(Lutaml::Model::Serializable)
          return if !node.equal?(root) && @entry_models[node]
          return if seen[node]

          seen[node] = true
          index_nested_node(node, entry, resolution)
          ModelWalker.each_child(node) do |child|
            walk_nested(child, entry, resolution, root, seen)
          end
        end

        def index_nested_node(node, entry, resolution)
          id = ModelWalker.attribute(node, :id).to_s
          anchor = ModelWalker.attribute(node, :anchor).to_s
          fragment = id.empty? ? anchor : id
          return if fragment.empty?

          href = "#{entry.route}##{fragment}"
          keys = [id, anchor].reject(&:empty?)
          doc_key = resolution.doc_key.to_s
          unless doc_key.empty?
            keys << "#{doc_key}##{fragment}"
            keys.concat([id, anchor].reject(&:empty?).map do |key|
              "#{doc_key}##{key}"
            end)
          end
          keys.uniq.each { |key| @targets[key] ||= href }
        end
      end
    end
  end
end
