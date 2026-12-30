# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Builds the target -> route/anchor index used to resolve links inside
      # rendered document content. Entry roots take precedence over elements
      # nested in another entry's subtree, and document keys qualify targets
      # shared between documents.
      class ContentIndex
        HEADING_NUMBER_ATTRIBUTES = %i[
          autonum number fmt_title fmt_name
        ].freeze
        NUMBER_LOCALITY_TYPES = %w[clause section annex].freeze
        LOCALITY_TYPES = %w[
          clause section annex table figure example
        ].freeze

        attr_reader :targets

        def initialize(entries, resolutions, aliases: {})
          @entries = entries
          @resolutions = resolutions
          @aliases = aliases || {}
          @targets = {}
          @document_targets = {}.compare_by_identity
          @document_heading_targets = {}.compare_by_identity
          @citation_documents = {}
          @document_citation_documents = {}.compare_by_identity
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
                             entry.title, href,
                             number: heading_number(resolution.model))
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
          index_nested_references(node, entry, resolution)
          ModelWalker.each_child(node) do |child|
            walk_nested(child, entry, resolution, root, seen)
          end
        end

        def index_nested_node(node, entry, resolution)
          href = register_element_target(
            ModelWalker.attribute(node, :id),
            ModelWalker.attribute(node, :anchor),
            entry, resolution
          )
          return if href.nil?

          register_heading(resolution.document || resolution.model,
                           node_title_text(node), href,
                           number: heading_number(node))
        end

        def index_nested_references(node, entry, resolution)
          ModelWalker.reference_items(node).each do |item|
            index_reference_item(item, entry, resolution)
          end
        end

        # A bibliography entry is Relaton item data carried by the node that
        # owns the references attribute: the renderer emits its id as the
        # HTML id, citations name it by anchor, so both keys resolve to the
        # page that carries the entry.
        def index_reference_item(item, entry, resolution)
          register_element_target(
            ModelWalker.attribute(item, :id),
            ModelWalker.attribute(item, :anchor),
            entry, resolution
          )
        end

        # Registers an element's id and anchor as link targets under the
        # entry's route — qualified by its document key — and returns the
        # route#fragment href, nil when the element carries neither.
        def register_element_target(id_value, anchor_value, entry, resolution)
          id = id_value.to_s
          anchor = anchor_value.to_s
          fragment = id.empty? ? anchor : id
          return nil if fragment.empty?

          href = "#{entry.route}##{fragment}"
          keys = element_keys(id, anchor, fragment, resolution)
          keys.each { |key| @targets[key] ||= href }
          scoped = document_target_map(resolution.document || resolution.model)
          keys.each { |key| scoped[key] ||= href }
          href
        end

        def document_target_map(document)
          @document_targets[document] ||= {}
        end

        def document_citation_map(document)
          @document_citation_documents[document] ||= {}
        end

        def element_keys(id, anchor, fragment, resolution)
          local = [id, anchor].reject(&:empty?)
          doc_key = resolution.doc_key.to_s
          return local if doc_key.empty?

          local + ["#{doc_key}##{fragment}"] +
            local.map { |key| "#{doc_key}##{key}" }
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
              scoped_targets = document_target_map(document)
              scoped_citations = document_citation_map(document)
              citation_keys(node).each do |key|
                @targets[key] = entry.route
                scoped_targets[key] = entry.route
                @citation_documents[key] = target_document
                scoped_citations[key] = target_document
              end
            end
          end
        end

        public

        # The targets in scope for a page rendered from `document`: the
        # document's own anchors and citation routes, overriding the
        # site-wide map where two documents reuse a local anchor.
        def document_targets(document)
          @document_targets[document] || {}
        end

        def citation_locality_href(target, locality, document: nil)
          cited = citation_document_for(target, document)
          return nil if cited.nil?

          type, text = parse_locality(locality)
          heading_href_for(@document_heading_targets[cited] || [],
                           type, text)
        end

        private

        def citation_document_for(target, document)
          key = target.to_s
          return @citation_documents[key] if document.nil?

          (@document_citation_documents[document] || {})[key]
        end

        def parse_locality(locality)
          text = locality.to_s.strip
          match = text.match(/\A([A-Za-z]+):(.*)\z/m)
          unless match && LOCALITY_TYPES.include?(match[1].downcase)
            return [nil, text]
          end

          [match[1].downcase, match[2].strip]
        end

        def heading_href_for(candidates, type, text)
          exact_number_href(candidates, type, text) ||
            title_heading_href(candidates, text)
        end

        def title_heading_href(candidates, text)
          signature = normalize_signature(text)
          return nil if signature.empty?

          exact = candidates.find do |key, _href, kind|
            kind == :title && key == signature
          end
          exact ? exact[1] : partial_heading_href(candidates, signature)
        end

        def exact_number_href(candidates, type, text)
          token = number_token_for(text, type)
          return nil if token.nil?

          found = candidates.find do |key, _href, kind|
            kind == :number && key == token
          end
          found && found[1]
        end

        def number_token_for(text, type)
          return nil if type && !NUMBER_LOCALITY_TYPES.include?(type)

          token = number_token(text)
          return nil if token.nil?
          return token if token.match?(/[A-Za-z.]/)
          return token if type

          nil
        end

        def number_token(text)
          value = text.to_s.strip
          value = value.sub(
            /\A(?:annex|appendix|clause|section|table|figure)\s+/i, ""
          )
          match = value.match(
            /\A(\d+(?:\.\d+)*|[A-Za-z](?:\.\d+)*)(?![A-Za-z0-9])/,
          )
          match && match[1].downcase
        end

        def normalize_number_signature(text)
          number_token(text) || normalize_signature(text)
        end

        def partial_heading_href(candidates, signature)
          matches = candidates.select do |key, _href, kind|
            kind == :title && partial_heading_key?(key, signature)
          end
          best = matches.max_by { |key, _href, _kind| key.length }
          best && best[1]
        end

        def partial_heading_key?(key, signature)
          key.length >= 4 && signature.include?(key)
        end

        def register_heading(document, title, href, number: nil)
          return if document.nil?

          entries = @document_heading_targets[document] ||= []
          register_heading_key(entries, title, href, :title)
          register_heading_key(entries, number, href, :number)
          register_annex_heading_key(entries, number, href)
        end

        def register_heading_key(entries, text, href, kind)
          signature = if kind == :number
                        normalize_number_signature(text)
                      else
                        normalize_signature(text)
                      end
          return if signature.empty?

          return if entries.any? do |key, target, entry_kind|
            key == signature && target == href && entry_kind == kind
          end

          entries << [signature, href, kind]
        end

        def register_annex_heading_key(entries, number, href)
          text = number.to_s.strip
          return unless text.match?(/\A[A-Za-z]\z/)

          register_heading_key(entries, "Annex #{text}", href, :number)
        end

        def heading_number(node)
          return nil unless node.is_a?(Lutaml::Model::Serializable)
          return nil unless node.class.attributes.keys.intersect?(
            HEADING_NUMBER_ATTRIBUTES,
          )

          explicit_heading_number(node) ||
            Metanorma::Document::Sts::Transformer::RenderedTextExtractor
              .autonum_of(node)
        rescue StandardError
          nil
        end

        def explicit_heading_number(node)
          %i[autonum number].each do |attribute|
            value = ModelWalker.attribute(node, attribute).to_s.strip
            return value unless value.empty?
          end
          nil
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
            items = ModelWalker.each_node(document).select do |node|
              !node.equal?(root_bibdata) && bibliographic_item?(node)
            end
            # The bibliography entries proper are Relaton item data, which
            # the attribute-keyed node walk does not reach.
            items.concat(ModelWalker.each_reference_item(document).to_a)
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
          return value if ModelWalker.reference_item?(value)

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
          # Only the complete title identifies a document: its intro, main
          # and part components are shared by every part of a standard
          # series, so a component alone would match unrelated parts.
          titles = attribute_values(node, :title).map do |item|
            title_text(item)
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
          if ModelWalker.reference_item?(node)
            return reference_values(node, name)
          end

          return [] unless node.is_a?(Lutaml::Model::Serializable)
          return [] unless node.class.attributes.key?(name)

          value = node.public_send(name)
          value.is_a?(Array) ? value.compact : [value].compact
        end

        # Relaton item data exposes its identifier and title collections as
        # accessors rather than Lutaml attributes.
        def reference_values(node, name)
          return [] unless %i[docidentifier title].include?(name)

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
