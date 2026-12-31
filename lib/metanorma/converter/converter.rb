require_relative "../standoc/version"
require_relative "../standoc/converter_registry"
require_relative "base"
require_relative "front"
require_relative "lists"
require_relative "ref"
require_relative "inline"
require_relative "anchor"
require_relative "blocks"
require_relative "section"
require_relative "table"
require_relative "utils"
require_relative "../cleanup/cleanup"
require_relative "../validate/validate"
require_relative "reqt"
require_relative "log"

module Metanorma
  module Standoc
    # A {Converter} implementation that generates Standoc output, and a document
    # schema encapsulation of the document for validation
    class Converter
      include ::Metanorma::Standoc::Base
      include ::Metanorma::Standoc::Front
      include ::Metanorma::Standoc::Lists
      include ::Metanorma::Standoc::Refs
      include ::Metanorma::Standoc::Inline
      include ::Metanorma::Standoc::Blocks
      include ::Metanorma::Standoc::Section
      include ::Metanorma::Standoc::Table
      include ::Metanorma::Standoc::Utils

      class << self
        # Register the flavor converter under the backend names it
        # serves, in Metanorma's own converter registry.
        def register_for(*backends)
          backends.each do |backend|
            ConverterRegistry.register(backend, self)
          end
        end

        # The converter instance for the model front end: initialized
        # from the document attribute shim as the flavor's semantic
        # metadata and reference host.
        def for_model(backend, node)
          new(backend, { document: node })
        end
      end

      register_for "standoc"

      $xreftext = {}

      attr_reader :bibdb, :lang, :script, :locale, :relaton_log, :libdir, :backend,
                  :novalid, :local_log, :output_dir, :filename, :files_to_delete,
                  :docstage_valid, :i18n

      def initialize(backend, opts)
        doc = opts&.dig(:document)
        doc&.delete_attribute("sectids") # no autoassign sect ids from title
        @backend = backend
        @libdir = File.dirname(self.class::_file || __FILE__)
        @c = HTMLEntities.new
        local_log(doc)
      end

      def local_log(doc)
        unless @log = doc&.options&.dig(:log)
          @log = Metanorma::Utils::Log.new
          @local_log = true
        end
        @log.add_msg(log_messages)
      end

      class << self
        attr_accessor :_file, :embed_hdr
      end

      def self.inherited(konv) # rubocop:disable Lint/MissingSuper
        konv._file = caller_locations(1..1).first.absolute_path
      end

      # path to isodoc assets in child gems
      def html_doc_path(file)
        File.join(@libdir, "../../isodoc/html", file)
      end

      def content(node)
        node.content
      end

      def skip(node, name = nil)
        name = name || node.node_name
        @log.add("STANDOC_29", node, params: [name])
        nil
      end

      alias_method :embedded, :content
      alias_method :verse, :quote
      alias_method :audio, :skip
      alias_method :video, :skip
      alias_method :inline_button, :skip
      alias_method :inline_kbd, :skip
      alias_method :inline_menu, :skip

      # Wrapper method to access validation functionality
      def validate_document_fragment(xml_fragment)
        validate_processor = validate_class.new(self)
        validate_processor.validate_document_fragment(xml_fragment)
      end
    end
  end
end
