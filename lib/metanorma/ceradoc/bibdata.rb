# frozen_string_literal: true

require "nokogiri"

module Metanorma
  module Ceradoc
    # Builds the flavor's bibdata model from Ceradoc document attributes by
    # reusing the flavor converter's metadata front end. The converter's
    # metadata methods read an attribute surface, not AsciiDoc content, so a
    # small attribute node is enough to reproduce the legacy bibdata exactly.
    module Bibdata
      class AttributeNode
        attr_reader :attributes

        def initialize(attributes)
          @attributes = attributes
        end

        def attr(name, default = nil)
          key = name.to_s
          @attributes.key?(key) ? @attributes[key] : default
        end

        def attr?(name)
          @attributes.key?(name.to_s)
        end

        def set_attr(name, value)
          @attributes[name.to_s] = value
        end

        def options
          { log: Metanorma::Utils::Log.new }
        end

        def document?
          true
        end

        def blocks?
          false
        end

        def attr_named(name)
          attr(name)
        end
      end

      def self.build(document, converter_class:, backend:)
        node = AttributeNode.new(attributes_for(document))
        converter = converter_class.new(backend, {})
        converter.init(node)
        builder = Nokogiri::XML::Builder.new
        converter.front(node, builder)
        builder.doc.root
      end

      def self.attributes_for(document)
        attrs = {}
        Array(document.attributes&.entries).each do |entry|
          attrs[entry.key.to_s] = entry.value.to_s
        end
        Array(document.children).grep(::Ceradoc::CoreModel::FrontmatterBlock).each do |frontmatter|
          ::Ceradoc::CoreModel::FrontmatterBlock::Codec.to_hash(frontmatter)
            .each { |key, value| attrs[key.to_s] = value.to_s }
        end
        attrs
      end
    end
  end
end
