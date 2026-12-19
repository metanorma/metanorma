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

        def initialize(entries, resolutions, aliases: {})
          @entries = entries
          @resolutions = resolutions
          @aliases = aliases || {}
          @targets = {}
          @document_heading_targets = {}.compare_by_identity
          @citation_documents = {}
          @entry_models = {}.compare_by_identity
          resolutions.each_value do |resolution|
            @entry_models[resolution.model] = true if resolution.model
          end
          index_entry_roots
          index_nested_elements
          index_cross_document_references
        end

        private

        def index_entry_roots
          @entries.each do |entry|
            resolution = @resolutions[entry.id]
            next if resolution.nil? || resolution.model.nil?

            fragment = root_fragment(resolution)
            href = fragment ? "#{entry.route}##{fragment}" : entry.route
            register_heading(resolution.document || resolution.model,
                             entry.title, href)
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
          register_heading(resolution.document || resolution.model,
                           node_title_text(node), href)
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

        # -- cross-document references -----------------------------------

        # Bibliography entries in one document that identify another document
        # in the collection (by shared document identifier or title) resolve
        # to that document's route instead of the local bibliography anchor.
        def index_cross_document_references
          signatures = document_signatures
          return if signatures.empty?

          documents.each do |document|
            citations_for(document).each do |node|
              reference = cross_document_reference(node, signatures, document)
              next if reference.nil?

              entry, target_document = reference
              citation_keys(node).each do |key|
                @targets[key] = entry.route
                @citation_documents[key] = target_document
              end
            end
          end
        end

        public

        def citation_locality_href(target, locality)
          document = @citation_documents[target.to_s]
          return nil if document.nil? || locality.to_s.strip.empty?

          signature = normalize_signature(locality)
          return nil if signature.empty?

          candidates = @document_heading_targets[document] || []
          best = candidates.select do |title_signature, _|
            title_signature.length >= 4 && signature.include?(title_signature)
          end.max_by { |title_signature, _| title_signature.length }
          best && best[1]
        end

        private

        def register_heading(document, title, href)
          return if document.nil?

          signature = normalize_signature(title)
          return if signature.empty?

          (@document_heading_targets[document] ||= []) <<
            [signature, href]
        end

        def node_title_text(node)
          return nil unless node.is_a?(Lutaml::Model::Serializable)
          return nil unless node.class.attributes.key?(:title)

          value = node.title
          texts = Array(value).map { |item| title_text(item) }
          texts = texts.reject(&:empty?)
          texts.empty? ? nil : texts.join(" ")
        rescue StandardError
          nil
        end

        def documents
          @documents ||= begin
            seen = {}.compare_by_identity
            @entries.each_with_object([]) do |entry, result|
              resolution = @resolutions[entry.id]
              next if resolution.nil? || resolution.model.nil?

              document = resolution.document || resolution.model
              next if seen[document]

              seen[document] = true
              result << document
            end
          end
        end

        def citations_for(document)
          @citations ||= {}.compare_by_identity
          @citations[document] ||= begin
            root_bibdata = root_bibdata(document)
            ModelWalker.each_node(document).select do |node|
              !node.equal?(root_bibdata) && bibliographic_item?(node)
            end
          end
        end

        def document_signatures
          return @document_signatures if defined?(@document_signatures)

          map = {}
          @entries.each do |entry|
            document = document_for_entry(entry)
            next if document.nil?

            bibdata = root_bibdata(document)
            keys = bibdata.nil? ? [] : signature_keys(bibdata)
            keys.concat(Array(@aliases[entry.id]).map do |value|
              normalize_signature(value)
            end.reject(&:empty?))
            keys.uniq.each do |key|
              (map[key] ||= []) << [entry, document]
            end
          end
          @document_signatures = map
        end

        def document_for_entry(entry)
          resolution = @resolutions[entry.id]
          if resolution
            document = resolution.document || resolution.model
            return document unless document.nil?
          end

          @entries.each do |candidate|
            next if candidate.id == entry.id
            next unless Array(candidate.ancestors).include?(entry.id.to_s)

            related = @resolutions[candidate.id]
            next if related.nil?

            document = related.document || related.model
            return document unless document.nil?
          end
          nil
        end

        def root_bibdata(model)
          return nil unless model.is_a?(Lutaml::Model::Serializable)
          return nil unless model.class.attributes.key?(:bibdata)

          value = model.bibdata
          value.is_a?(Lutaml::Model::Serializable) ? value : nil
        end

        def cross_document_reference(node, signatures, document)
          candidates = signature_keys(node).flat_map do |key|
            signatures[key] || []
          end.uniq { |entry, _doc| entry.id }
          candidates.reject! do |_entry, target_document|
            target_document.equal?(document)
          end
          return nil if candidates.empty?

          candidates.find do |candidate, _doc|
            root_entry?(candidate)
          end || candidates.find do |candidate, _doc|
            candidate.node_type.to_s == "document"
          end || candidates.first
        end

        def root_entry?(entry)
          resolution = @resolutions[entry.id]
          return false if resolution.nil? || resolution.model.nil?
          return false unless resolution.document

          resolution.model.equal?(resolution.document)
        end

        def bibliographic_item?(node)
          return false unless node.is_a?(Lutaml::Model::Serializable)

          attributes = node.class.attributes
          attributes.key?(:docidentifier) && attributes.key?(:title) &&
            (attributes.key?(:anchor) || attributes.key?(:id))
        end

        def citation_keys(node)
          [
            ModelWalker.attribute(node, :id),
            ModelWalker.attribute(node, :anchor),
          ].compact.map(&:to_s).reject(&:empty?).uniq
        end

        def signature_keys(node)
          keys = []
          attribute_values(node, :docidentifier).each do |item|
            text = identifier_text(item)
            key = normalize_signature(text)
            keys << key unless key.empty?
            base = normalize_signature(undated_identifier(text))
            keys << base unless base.empty?
          end
          titles = attribute_values(node, :title).map { |item| title_text(item) }
          attribute_values(node, :title).each do |item|
            key = normalize_signature(title_text(item))
            keys << key unless key.empty?
          end
          combined = normalize_signature(titles.join(" "))
          keys << combined unless combined.empty?
          keys.select { |key| key.length >= 4 }.uniq
        end

        # A dated identifier ("ISO 32000-2:2020") also matches its undated
        # base ("ISO 32000-2"), so citations of an edition resolve to the
        # document designated by that base identifier.
        def undated_identifier(text)
          text.to_s.sub(/[:\s-]*(?:19|20)\d{2}\s*(?:\([^)]*\))?\s*\z/, "")
        end

        def attribute_values(node, name)
          return [] unless node.is_a?(Lutaml::Model::Serializable)
          return [] unless node.class.attributes.key?(name)

          value = node.public_send(name)
          value.is_a?(Array) ? value.compact : [value].compact
        end

        def identifier_text(item)
          if item.is_a?(Lutaml::Model::Serializable) &&
              item.class.attributes.key?(:id)
            item.id.to_s
          else
            item.to_s
          end
        end

        def title_text(item)
          return item.to_s if item.is_a?(String)

          text = Metanorma::Document::PlainText.call(item).to_s
          text.empty? ? item.to_s : text
        rescue StandardError
          item.to_s
        end

        def normalize_signature(text)
          text.to_s.downcase.gsub(/[^a-z0-9]+/, "")
        end
      end
    end
  end
end
