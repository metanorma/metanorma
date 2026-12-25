# frozen_string_literal: true

require "nokogiri"

module Metanorma
  module Ceradoc
    # Assembles the flavor's semantic XML from the built document model, and
    # completes it with the flavor cleanup passes that hold on a document
    # already in its final semantic shape. Those passes contribute the data
    # the document model cannot know (the section titles the flavor
    # prescribes, the metadata extension, the copyright boilerplate and the
    # term-definition boilerplate, the TOC levels, the citation text of
    # bibliographic references), resolve the model's source forms (term and
    # symbol anchors, origin citations, data-URI images), normalize quotes
    # and hash the identifiers. The passes that restructure the Asciidoctor
    # draft (preface/annex/bibliography placement, term definitions,
    # concept macros, bibliography retrieval) are the builder's work.
    class SemanticXml

      ENRICHMENT_PASSES = %i[
        sections_names_cleanup
        metadata_cleanup
        biblio_cleanup
        reference_names
        symbols_cleanup
        origin_cleanup
        termlookup_cleanup
        docidentifier_cleanup
        boilerplate_cleanup
        pres_metadata_cleanup
        toc_cleanup
        smartquotes_cleanup
        empty_element_cleanup
        img_cleanup
        anchor_cleanup
        metadata_cleanup_final
      ].freeze

      def self.build(root, converter, validate: false)
        new(converter).build(root, validate: validate)
      end

      def initialize(converter)
        @converter = converter
      end

      def build(root, validate: false)
        document = serialize(root)
        enrich(document)
        document.root.add_namespace(nil, @converter.xml_namespace)
        @converter.validate_class.new(@converter).validate(document) if validate
        @converter.to_xml(document)
      end

      # The model serialized into the semantic XML the flavor's passes read:
      # the whitespace layout the legacy front end would have left in the
      # tree, with the front end's line breaks inserted around the element
      # boundaries.
      def serialize(root)
        document = Nokogiri::XML(root.to_xml)
        document.remove_namespaces!
        document.xpath("//text()").each do |node|
          node.remove if node.content.strip.empty?
        end
        layout = SemanticLayout.new(@converter)
        layout.indent_bibliography(document)
        xml = @converter.insert_xml_cr(
          document.to_xml(
            encoding: "UTF-8", indent: 0,
            save_with: Nokogiri::XML::Node::SaveOptions::AS_XML
          ),
        )
        layout.layout(Nokogiri::XML(xml))
      end

      private

      def enrich(document)
        cleanup = @converter.cleanup_class.new(@converter)
        ENRICHMENT_PASSES.each { |pass| cleanup.public_send(pass, document) }
      end
    end
  end
end
