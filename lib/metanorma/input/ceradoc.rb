# frozen_string_literal: true

module Metanorma
  module Input
    # Ceradoc input processor: parses the source through Ceradoc, builds
    # the flavor's Metanorma document model from the CoreModel, and
    # assembles the semantic XML through the flavor's cleanup passes, for
    # the existing output pipeline. This replaces the Asciidoctor front
    # end without changing the document model contract downstream.
    class Ceradoc < Base
      # +type+ is the flavor's Asciidoctor backend name, as for
      # {Metanorma::Input::Asciidoc#process}; the model root comes from
      # +options[:type]+.
      def process(file, filename, type, options = {})
        core = Metanorma::Ceradoc::Source.parse(
          file,
          base_dir: options[:base_dir] ||
            File.dirname(File.expand_path(filename || ".")),
          resolve_includes: options.fetch(:resolve_includes, true),
        )
        node = Metanorma::Ceradoc::AttributeNode.from_document(
          core, filename:, backend: type, output_dir: options[:output_dir],
                    novalid: options[:novalid], log: options[:log],
        )
        converter = Metanorma::Ceradoc::SemanticConverter.for(type, node)
        root = Metanorma::Ceradoc::Builder.build(
          core,
          root_class: Metanorma::Ceradoc.root_class_for(options[:type]),
          converter: converter,
          node: node,
        )
        Metanorma::Ceradoc::SemanticXml.build(root, converter,
                                              validate: !options[:novalid])
      end
    end
  end
end
