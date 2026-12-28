# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Resolves a collection node's payload reference to the actual document
      # model (or an already-rendered Content) to project for that entry.
      # Payloads may be supplied by node id, canonical identity, alias or
      # payload reference; documents may be supplied as a document key to
      # root model mapping and are searched for a referenced fragment.
      #
      # A view entry selected at clause/section grain carries no payload of
      # its own: its page content is the fragment of that node inside the
      # model tree of the nearest ancestor that carries a payload (the
      # document or section payload). The fragment is located in the model
      # tree — by the node's authored anchor, model element id, number or
      # title — never by slicing rendered output.
      class PayloadCatalog
        Resolution = Struct.new(
          :model, :document, :content, :source_ref, :doc_key, :family,
          keyword_init: true
        )

        DOCUMENT_KINDS = %w[document publication].freeze
        # Node kinds whose page is a fragment of the payload's model tree
        # rather than the whole document root.
        FRAGMENT_KINDS = %w[section annex clause subclause].freeze

        def initialize(payloads: {}, documents: {})
          @payloads = {}
          @documents = {}
          normalize_documents(documents)
          normalize_payloads(payloads)
        end

        def resolve(node, ancestors: [])
          return nil if node.nil?

          direct = direct_resolution(node)
          return direct if direct

          document_resolution(node) || fragment_resolution(node, ancestors)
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
            root_resolution(value, key, source_ref, family, node: node)
          else
            non_root_resolution(value, key, source_ref, family)
          end
        end

        def root_resolution(root, key, source_ref, family, node: nil)
          doc_key = key.split("#", 2).first
          fragment = fragment_for(key, source_ref)
          model = if fragment
                    find_in_document(root, fragment)
                  elsif fragment_kind?(node)
                    find_fragment(root, node)
                  else
                    root
                  end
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
          doc_key = if key.include?("#")
                      key.split("#", 2).first
                    elsif source_ref.include?("#")
                      source_ref.split("#", 2).first
                    else
                      key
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
              if model
                return Resolution.new(
                  model: model,
                  document: root,
                  source_ref: ref,
                  doc_key: ref,
                  family: node.payload&.family.to_s,
                )
              end
            end
          end
          search_documents(node)
        end

        def document_node_model(root, node)
          return root if DOCUMENT_KINDS.include?(node.kind.to_s)
          return find_fragment(root, node) if fragment_kind?(node)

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

        # A view entry node with no payload of its own (a clause or section
        # selected from the graph): walk the ancestor chain nearest first
        # until an ancestor resolves to a payload model, and take the
        # matching fragment of that model tree. The ancestor's document root
        # stays the rendering context (flavor labels, citation localities).
        def fragment_resolution(node, ancestors)
          Array(ancestors).reverse_each do |ancestor|
            ancestor = ancestor.node if ancestor.respond_to?(:node)
            next if ancestor.nil?

            base = direct_resolution(ancestor) ||
              document_resolution(ancestor)
            next if base.nil? || base.content || base.model.nil?

            model = find_fragment(base.model, node)
            next if model.nil?

            return Resolution.new(
              model: model,
              document: base.document || document_root(base.model),
              source_ref: base.source_ref,
              doc_key: base.doc_key,
              family: node.payload&.family.to_s,
            )
          end
          nil
        end

        def document_root(model)
          ModelWalker.root_model?(model) ? model : nil
        end

        def fragment_kind?(node)
          return false if node.nil?

          FRAGMENT_KINDS.include?(node.kind.to_s)
        end

        # Locate the model element of a graph node in a payload model tree:
        # its authored anchor, the source model element id, its number (the
        # loose-leaf section grain), then its normalized title.
        def find_fragment(root, node)
          index = index_for(root)
          fragment_keys(node).each do |key|
            model = index[key]
            return model if model
          end

          number = fragment_number(node)
          if number
            model = number_index_for(root)[number]
            return model if model
          end

          title = normalize_title(node_title(node))
          return nil if title.empty?

          title_index_for(root)[title]
        end

        def fragment_keys(node)
          keys = []
          if node.respond_to?(:metadata_value)
            keys << node.metadata_value("anchor")
            keys << node.metadata_value("model_id")
          end
          keys.concat(Array(node.aliases)) if node.respond_to?(:aliases)
          keys << node.id if node.respond_to?(:id)
          keys.map(&:to_s).reject(&:empty?).uniq
        end

        def fragment_number(node)
          return nil unless fragment_kind?(node)
          return nil unless node.respond_to?(:metadata_value)

          value = node.metadata_value("number").to_s.strip
          value.empty? ? nil : value
        end

        def node_title(node)
          node.respond_to?(:title) ? node.title.to_s : ""
        end

        def normalize_title(text)
          text.to_s.downcase.gsub(/[^a-z0-9]+/, "")
        end

        def number_index_for(root)
          @number_indexes ||= {}.compare_by_identity
          @number_indexes[root] ||= begin
            index = {}
            ModelWalker.each_node(root) do |model|
              value = ModelWalker.attribute(model, :number)
              next if value.nil? || value.to_s.strip.empty?

              index[value.to_s.strip] ||= model
            end
            index
          end
        end

        def title_index_for(root)
          @title_indexes ||= {}.compare_by_identity
          @title_indexes[root] ||= begin
            index = {}
            ModelWalker.each_node(root) do |model|
              title = model_title(model)
              next if title.empty?

              index[title] ||= model
            end
            index
          end
        end

        def model_title(model)
          return "" unless model.is_a?(Lutaml::Model::Serializable)
          return "" unless model.class.attributes.key?(:title)

          value = model.title
          text = if value.is_a?(String)
                   value
                 elsif value.nil?
                   ""
                 else
                   Metanorma::Document::PlainText.call(value).to_s
                 end
          normalize_title(text)
        rescue StandardError
          ""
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
