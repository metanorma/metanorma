# frozen_string_literal: true

require "fileutils"
require "moxml"
require_relative "../document/xml_document"

module Metanorma
  module Input
    # Model-driven input processor: parses the source into the CoreModel,
    # builds the flavor's Metanorma document model from it, runs the
    # flavor's semantic-XML validation (as the legacy converter does) and
    # returns the serialized model for the output pipeline.
    class Document
      # +type+ is the flavor's backend identifier; the model root comes
      # from +options[:type]+.
      def process(file, filename, type, options = {})
        root, converter = build(file, filename, type, options)
        xml = serialize(root)
        validate(converter, xml)
        xml
      end

      # Build the document model without serializing it to XML. Returns
      # [root, converter] so a caller that keeps the model in memory can
      # build its DOM directly (Metanorma::Compile's lazy semantic path)
      # and validate a disposable copy of that DOM.
      def build(file, filename, type, options = {})
        docfile = options[:docfile] || filename
        core = Metanorma::Document::Builder::Source.parse(
          file,
          base_dir: options[:base_dir] ||
            File.dirname(File.expand_path(filename || ".")),
          resolve_includes: options.fetch(:resolve_includes, true),
          docfile: docfile,
        )
        node = Metanorma::Document::Builder::Attributes.from_document(
          core, filename: docfile, backend: type,
                    output_dir: options[:output_dir],
                    novalid: options[:novalid], log: options[:log],
                    extra_attributes: options[:model_attributes] || {},
        )
        builder = Metanorma::Document::Builder
        converter = builder::FlavorConverter.for(type, node)
        if options[:validation_gate]
          converter.validation_gate = options[:validation_gate]
        end
        root = builder.build(
          core,
          root_class: builder.root_class_for(options[:type]),
          converter: converter,
          node: node,
        )
        # The source CoreModel and its builder are dead once the document
        # model is built; dropping them lets GC reclaim the parse model
        # while the document serializes instead of keeping it live.
        core = nil
        node = nil
        builder = nil
        [root, converter]
      end

      # The model's text is character data: escape it on emission rather
      # than passing named entities (a literal `&nbsp;` in the source)
      # through as markup, which would emit a non-XML entity reference.
      def serialize(root)
        root.to_xml(declaration: true, encoding: "UTF-8",
                    escape_entities: true, indent: 0)
      end

      # Validate a native Leptris document as a disposable copy, so the
      # document the presentation pass transforms is never mutated by
      # validation.
      def validate_native(converter, document)
        return if converter.novalid || converter.in_isolated_conversion?

        copy = Metanorma::Document::XMLDocument.wrap(document.dup)
        validate_document(converter, copy)
      end

      private

      # The flavor's semantic-XML validation, as the legacy converter's
      # makexml runs it after cleanup: the content checks address the
      # unqualified document (the legacy converter declares the XML
      # namespace only after them, and the validator re-declares it for
      # the schema check), so the model's own namespace declaration is
      # removed from the validation copy before the checks run.
      def validate(converter, xml)
        return if converter.novalid || converter.in_isolated_conversion?

        validate_document(converter, Moxml.new(:leptris).parse(xml))
      end

      def validate_document(converter, doc)
        return if converter.novalid || converter.in_isolated_conversion?

        validator = converter.validate_class.new(converter)
        doc.root&.delete("xmlns")
        validator.validate(doc)
      ensure
        Array(validator&.files_to_delete).each { |file| FileUtils.rm_f(file) }
      end
    end
  end
end
