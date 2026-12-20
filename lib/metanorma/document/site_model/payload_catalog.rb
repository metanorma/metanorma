# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Resolves a collection node's payload reference to the actual document
      # model (or an already-rendered Content) to project for that entry.
      # Payloads may be supplied by node id, canonical identity, alias or
      # payload reference; documents may be supplied as a document key to
      # root model mapping and are searched for a referenced fragment.
      class PayloadCatalog
        Resolution = Struct.new(
          :model, :document, :content, :source_ref, :doc_key, :family,
          keyword_init: true
        )

        DOCUMENT_KINDS = %w[document publication].freeze

        def initialize(payloads: {}, documents: {})
          @payloads = {}
          @documents = {}
          normalize_documents(documents)
          normalize_payloads(payloads)
        end

        def resolve(node)
          return nil if node.nil?

          direct = direct_resolution(node)
          return direct if direct

          document_resolution(node)
        end

        private

        def normalize_documents(documents)
          return unless documents.is_a?(Hash)

          documents.each do |key, model|
            next if key.to_s.empty? || model.nil?

            @documents[key.to_s] = model
          end
        end

        def normalize_payloads(payloads)
          return unless payloads.is_a?(Hash)

          payloads.each do |key, value|
            next if key.to_s.empty? || value.nil?

            name = key.to_s
            @payloads[name] = value
            register_document_from_payload(name, value)
          end
        end

        def register_document_from_payload(key, value)
          return unless value.is_a?(Lutaml::Model::Serializable)
          return unless ModelWalker.root_model?(value)

          if key.include?("#")
            doc_key, = key.split("#", 2)
            @documents[doc_key] ||= value unless doc_key.empty?
          else
            @documents[key] ||= value
          end
        end

        def direct_resolution(node)
          candidate_keys(node).each do |key|
            value = @payloads[key]
            next if value.nil?

            resolution = resolution_for(value, key, node)
            return resolution if resolution
          end
          nil
        end

        def candidate_keys(node)
          keys = [node.id.to_s, node.canonical_id.to_s]
          keys.concat(Array(node.aliases).map(&:to_s))
          ref = node.payload&.ref.to_s
          keys << ref unless ref.empty?
          keys.reject(&:empty?).uniq
        end

        def resolution_for(value, key, node)
          if value.is_a?(Content)
            return Resolution.new(
              content: value,
              source_ref: key,
              family: node.payload&.family.to_s,
            )
          end
          return nil unless value.is_a?(Lutaml::Model::Serializable)

          ref = node.payload&.ref.to_s
          source_ref = ref.empty? ? key : ref
          family = node.payload&.family.to_s
          if ModelWalker.root_model?(value)
            root_resolution(value, key, source_ref, family)
          else
            non_root_resolution(value, key, source_ref, family)
          end
        end

        def root_resolution(root, key, source_ref, family)
          doc_key = key.split("#", 2).first
          fragment = fragment_for(key, source_ref)
          model = fragment ? find_in_document(root, fragment) : root
          return nil if model.nil?

          Resolution.new(
            model: model,
            document: root,
            source_ref: source_ref,
            doc_key: doc_key,
            family: family,
          )
        end

        def non_root_resolution(model, key, source_ref, family)
          doc_key = key.include?("#") ? key.split("#", 2).first : nil
          if doc_key.nil? && source_ref.include?("#")
            doc_key, = source_ref.split("#", 2)
          end
          document = doc_key ? @documents[doc_key] : nil
          Resolution.new(
            model: model,
            document: document,
            source_ref: source_ref,
            doc_key: doc_key,
            family: family,
          )
        end

        def fragment_for(key, source_ref)
          return key.split("#", 2)[1] if key.include?("#")

          unless source_ref.empty? || source_ref == key
            ref_key, fragment = source_ref.split("#", 2)
            if fragment && !fragment.empty? && ref_key == key
              return fragment
            end
          end
          nil
        end

        def document_resolution(node)
          ref = node.payload&.ref.to_s
          if ref.include?("#")
            doc_key, fragment = ref.split("#", 2)
            root = @documents[doc_key]
            return nil if root.nil?

            model = find_in_document(root, fragment)
            return nil if model.nil?

            return Resolution.new(
              model: model,
              document: root,
              source_ref: ref,
              doc_key: doc_key,
              family: node.payload&.family.to_s,
            )
          end
          unless ref.empty?
            root = @documents[ref]
            if root
              model = document_node_model(root, node)
              return Resolution.new(
                model: model,
                document: root,
                source_ref: ref,
                doc_key: ref,
                family: node.payload&.family.to_s,
              )
            end
          end
          search_documents(node)
        end

        def document_node_model(root, node)
          return root if DOCUMENT_KINDS.include?(node.kind.to_s)

          fragment = node.id.to_s
          return root if fragment.empty?

          find_in_document(root, fragment) || root
        end

        def search_documents(node)
          fragment = node.id.to_s
          return nil if fragment.empty?

          @documents.each do |doc_key, root|
            model = find_in_document(root, fragment)
            next if model.nil?

            return Resolution.new(
              model: model,
              document: root,
              source_ref: node.payload&.ref.to_s,
              doc_key: doc_key,
              family: node.payload&.family.to_s,
            )
          end
          nil
        end

        def find_in_document(root, fragment)
          index_for(root)[fragment.to_s]
        end

        def index_for(root)
          @indexes ||= {}.compare_by_identity
          @indexes[root] ||= build_index(root)
        end

        def build_index(root)
          index = {}
          ModelWalker.each_node(root) do |model|
            [ModelWalker.attribute(model, :id),
             ModelWalker.attribute(model, :anchor)].each do |key|
              next if key.nil? || key.to_s.empty?

              index[key.to_s] ||= model
            end
          end
          index
        end
      end
    end
  end
end
