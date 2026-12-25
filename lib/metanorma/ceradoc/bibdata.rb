# frozen_string_literal: true

require "nokogiri"

module Metanorma
  module Ceradoc
    # Builds the flavor's bibdata through the flavor converter's metadata
    # front end, in the shape the document model parses. The front end
    # reads an attribute surface, not AsciiDoc content, so the attribute
    # node is enough to reproduce the legacy bibdata exactly.
    module Bibdata
      # +node+ is the AttributeNode the converter was initialized with.
      def self.build(node, converter)
        builder = Nokogiri::XML::Builder.new
        converter.front(node, builder)
        document = builder.doc
        # The front end emits some element names with underscores
        # (project_number); the cleanup's document-wide element-name
        # normalization is what turns them into the model's names.
        converter.cleanup_class.new(converter).element_name_cleanup(document)
        document.root
      end
    end
  end
end
