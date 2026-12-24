# frozen_string_literal: true

module Metanorma
  module Input
    # Ceradoc input processor: builds the flavor's Metanorma document
    # model directly from AsciiDoc through Ceradoc, then serializes the
    # model to semantic XML for the existing output pipeline. This
    # replaces the Asciidoctor front end without changing the document
    # model contract downstream.
    class Ceradoc < Base
      def process(file, filename, type, options = {})
        root_class = Metanorma::Ceradoc.root_class_for(type)
        document = Metanorma::Ceradoc::Builder.parse(
          file,
          format: :asciidoc,
          root_class: root_class,
          base_dir: options[:base_dir] ||
            File.dirname(File.expand_path(filename || ".")),
          resolve_includes: options.fetch(:resolve_includes, true),
        )
        document.to_xml
      end
    end
  end
end
