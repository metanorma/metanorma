require "asciidoctor"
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
require_relative "macros"
require_relative "log"

module Metanorma
  module Standoc
    # A {Converter} implementation that generates Standoc output, and a document
    # schema encapsulation of the document for validation
    class Converter
      Asciidoctor::Extensions.register do
        preprocessor Metanorma::Standoc::ResolveIncludePreprocessor
        # The lutaml plugin's macros register when a consumer declares the
        # plugin (see macros.rb); a bare library install omits them rather
        # than failing on constants it does not carry.
        if defined?(Metanorma::Plugin::Lutaml::LutamlDataPreprocessor)
          preprocessor Metanorma::Plugin::Lutaml::LutamlDataPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::LutamlXsdPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::LutamlJsonschemaPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::LutamlPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::LutamlUmlDatamodelDescriptionPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::LutamlEaXmiPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::LutamlEaUmlPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::XmiPartialLoadPreprocessor
          inline_macro Metanorma::Plugin::Lutaml::LutamlFigureInlineMacro
          inline_macro Metanorma::Plugin::Lutaml::LutamlTableInlineMacro
          block_macro Metanorma::Plugin::Lutaml::LutamlDiagramBlockMacro
          block_macro Metanorma::Plugin::Lutaml::LutamlEaDiagramBlockMacro
          block Metanorma::Plugin::Lutaml::LutamlDiagramBlock
          block_macro Metanorma::Plugin::Lutaml::LutamlGmlDictionaryBlockMacro
          block Metanorma::Plugin::Lutaml::LutamlGmlDictionaryBlock
        end
        if defined?(Metanorma::Plugin::Lutaml::LutamlKlassTableBlockMacro)
          block_macro Metanorma::Plugin::Lutaml::LutamlKlassTableBlockMacro
          block_macro Metanorma::Plugin::Lutaml::LutamlEnumTableBlockMacro
        end
        if defined?(Metanorma::Plugin::Plantuml::BlockProcessor)
          block Metanorma::Plugin::Plantuml::BlockProcessor
          block_macro Metanorma::Plugin::Plantuml::ImageBlockMacroProcessor
        end
        preprocessor Metanorma::Standoc::EmbedIncludeProcessor
        preprocessor Metanorma::Standoc::LinkProtectPreprocessor
        preprocessor Metanorma::Standoc::PassProtectPreprocessor
        if defined?(Metanorma::Plugin::Lutaml::Json2TextPreprocessor)
          preprocessor Metanorma::Plugin::Lutaml::Json2TextPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::Yaml2TextPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::Data2TextPreprocessor
          preprocessor Metanorma::Plugin::Lutaml::LutamlXmiUmlPreprocessor
        end
        # MonospaceProtect must run AFTER the content-injecting preprocessors
        # (json2text/yaml2text/data2text, XMI) so that monospace in their
        # injected content is protected from Asciidoctor character
        # substitution too, consistently with hand-authored adoc.
        # metanorma/iso-10303#208
        preprocessor Metanorma::Standoc::MonospaceProtectPreprocessor
        if defined?(Metanorma::Plugin::Glossarist::DatasetPreprocessor)
          preprocessor Metanorma::Plugin::Glossarist::DatasetPreprocessor
        end
        preprocessor Metanorma::Standoc::NamedEscapePreprocessor
        inline_macro Metanorma::Standoc::PreferredTermInlineMacro
        inline_macro Metanorma::Standoc::DateInlineMacro
        inline_macro Metanorma::Standoc::QrInlineMacro
        # PassFormat must run before Span (and the other bracketed inline macros
        # below) so that a nested pass/pass-format passthrough is resolved to a
        # bracket-free placeholder before Span delimits its own [...]; otherwise
        # Span stops at the inner passthrough's ] and over-captures. See
        # metanorma-standoc#1221.
        inline_macro Metanorma::Standoc::PassFormatInlineMacro
        inline_macro Metanorma::Standoc::SpanInlineMacro
        inline_macro Metanorma::Standoc::AltTermInlineMacro
        inline_macro Metanorma::Standoc::AdmittedTermInlineMacro
        inline_macro Metanorma::Standoc::DeprecatedTermInlineMacro
        inline_macro Metanorma::Standoc::RelatedTermInlineMacro
        inline_macro Metanorma::Standoc::DomainTermInlineMacro
        inline_macro Metanorma::Standoc::InheritInlineMacro
        inline_macro Metanorma::Standoc::HTML5RubyMacro
        inline_macro Metanorma::Standoc::IdentifierInlineMacro
        inline_macro Metanorma::Standoc::ConceptInlineMacro
        inline_macro Metanorma::Standoc::AutonumberInlineMacro
        inline_macro Metanorma::Standoc::LangVariantInlineMacro
        inline_macro Metanorma::Standoc::FootnoteBlockInlineMacro
        inline_macro Metanorma::Standoc::TermRefInlineMacro
        inline_macro Metanorma::Standoc::SymbolRefInlineMacro
        inline_macro Metanorma::Standoc::IndexXrefInlineMacro
        inline_macro Metanorma::Standoc::IndexRangeInlineMacro
        inline_macro Metanorma::Standoc::AddMacro
        inline_macro Metanorma::Standoc::DelMacro
        inline_macro Metanorma::Standoc::ModifiedInlineMacro
        inline_macro Metanorma::Standoc::FormInputMacro
        inline_macro Metanorma::Standoc::FormLabelMacro
        inline_macro Metanorma::Standoc::FormTextareaMacro
        inline_macro Metanorma::Standoc::FormSelectMacro
        inline_macro Metanorma::Standoc::FormOptionMacro
        inline_macro Metanorma::Standoc::ToCInlineMacro
        inline_macro Metanorma::Standoc::StdLinkInlineMacro
        inline_macro Metanorma::Standoc::NumberInlineMacro
        inline_macro Metanorma::Standoc::TrStyleInlineMacro
        inline_macro Metanorma::Standoc::TdStyleInlineMacro
        inline_macro Metanorma::Standoc::AnchorInlineMacro
        inline_macro Metanorma::Standoc::SourceIdInlineMacro
        inline_macro Metanorma::Standoc::SourceIncludeInlineMacro
        block Metanorma::Standoc::ToDoAdmonitionBlock
        block Metanorma::Standoc::EditorAdmonitionBlock
        block Metanorma::Standoc::PseudocodeBlockMacro
        block_macro Metanorma::Standoc::ColumnBreakBlockMacro
      end

      include ::Asciidoctor::Converter
      include ::Asciidoctor::Writer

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
        # serves: in Metanorma's own registry, which the model front end
        # resolves, and in Asciidoctor's registry for the legacy parser.
        def register_for(*backends)
          backends.each do |backend|
            ConverterRegistry.register(backend, self)
          end
          super
        end

        # The converter instance for the model front end: initialized
        # from the document attribute shim, without the Asciidoctor
        # converter machinery (there is no Asciidoctor document or
        # backend trait to register on that path).
        def for_model(backend, node)
          new(backend, { document: node, model: true })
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
        # The model front end initializes the converter as its metadata
        # host: no Asciidoctor converter initializer or backend traits.
        unless opts && opts[:model]
          super
          basebackend "html"
          outfilesuffix ".xml"
        end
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
