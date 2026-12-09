# frozen_string_literal: true

require "digest"
require "json"
require "metanorma/document"
require "metanorma/document/sts/transformer/source_order"

module Metanorma
  module Document
    module Site
      # Read typed attributes in source order, without serializing back to XML.
      module ModelTree
        module_function

        def children(model)
          names = model.class.mappings_for(:xml).elements.to_h do |rule|
            [rule.to, rule.name.to_s.tr("-", "_").to_sym]
          end
          Sts::Transformer::SourceOrder.entries(model).filter_map do |attr, value|
            next unless value.is_a?(Lutaml::Model::Serializable)

            [names.fetch(attr, attr), value]
          end
        end

        # What sits directly in a document's section containers (preface,
        # sections, bibliography) that is not itself a section: paragraphs,
        # floating titles and the like. They belong to the document's page.
        def container_content(model)
          children(model).flat_map do |name, container|
            next [] unless Graph::CONTAINERS.include?(name)

            children(container).reject { |pair| Graph::SECTIONS.include?(pair.first) }
          end
        end

        def content_hash(model)
          Digest::SHA256.hexdigest(JSON.generate(snapshot(model)))
        end

        # Attribute values preserve content; the order record distinguishes
        # interleaved elements and mixed text with otherwise identical values.
        # Include the whole subtree, so a child edit invalidates its ancestors.
        def snapshot(value)
          case value
          when Lutaml::Model::Serializable
            attributes = value.class.attributes.keys.sort.map do |name|
              [name, snapshot(value.public_send(name))]
            end
            order = Array(value.element_order).map { |e| [e.type, e.name] }
            [value.class.name, attributes, order]
          when Array
            value.map { |item| snapshot(item) }
          else
            value
          end
        end
      end
    end
  end
end
