# frozen_string_literal: true

module Metanorma
  module Input
    # Model-driven input processor: parses the source into the CoreModel,
    # builds the flavor's Metanorma document model from it, and returns the
    # model's serialization for the output pipeline.
    class Document < Base
      # +type+ is the flavor's Asciidoctor backend name, as for
      # {Metanorma::Input::Asciidoc#process}; the model root comes from
      # +options[:type]+.
      def process(file, filename, type, options = {})
        core = Metanorma::Document::Builder::Source.parse(
          file,
          base_dir: options[:base_dir] ||
            File.dirname(File.expand_path(filename || ".")),
          resolve_includes: options.fetch(:resolve_includes, true),
          docfile: filename,
        )
        node = Metanorma::Document::Builder::Attributes.from_document(
          core, filename:, backend: type, output_dir: options[:output_dir],
                    novalid: options[:novalid], log: options[:log],
                    extra_attributes: options[:model_attributes] || {},
        )
        converter = Metanorma::Document::Builder::FlavorConverter.for(type, node)
        root = Metanorma::Document::Builder.build(
          core,
          root_class: Metanorma::Document::Builder.root_class_for(options[:type]),
          converter: converter,
          node: node,
        )
        # The model's text is character data: escape it on emission rather
        # than passing named entities (a literal `&nbsp;` in the source)
        # through as markup, which would emit a non-XML entity reference.
        root.to_xml(declaration: true, encoding: "UTF-8",
                    escape_entities: true, indent: 0)
      end
    end
  end
end
