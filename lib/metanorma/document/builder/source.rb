# frozen_string_literal: true

require_relative "../builder"
require_relative "source/parse_handoff"

module Metanorma
  module Document
    class Builder
      # The source front end: source text in any Ceradoc input format to
      # the CoreModel document the builder consumes. A format with source
      # rules of its own is a Format adapter (a subclass declaring the
      # Ceradoc format names it serves); every other Ceradoc format parses
      # through the generic adapter.
      class Source
        # Adapter classes by Ceradoc format name, filled as adapters
        # declare their format names (Format.format_names).
        ADAPTERS = {} # rubocop:disable Style/MutableConstant

        # One source parse's document context, exposed to source
        # preprocessors registered on Ceradoc's before_parse hook. Plugin
        # macros (metanorma-plugin-*) resolve their file paths against the
        # document's directory and keep per-document state in +attributes+
        # across the document and its includes.
        class Context
          attr_reader :base_dir, :docfile, :attributes
          # The directory of the source file whose text is being parsed:
          # the document's own directory at the top level, and the
          # including file's directory while an included file is parsed.
          # Source preprocessors resolve paths relative to the file they
          # are reading through it.
          attr_accessor :current_dir

          def initialize(base_dir: nil, docfile: nil, attributes: nil)
            @base_dir = base_dir && File.expand_path(base_dir)
            @docfile = if docfile
                         File.expand_path(docfile)
                       elsif @base_dir
                         File.join(@base_dir, "document.adoc")
                       end
            @attributes = attributes || {}
            @attributes["docfile"] ||= @docfile if @docfile
            @current_dir = @docfile ? File.dirname(@docfile) : @base_dir
          end
        end

        CONTEXT_KEY = :metanorma_document_source_context

        class << self
          # +format+ is a Ceradoc input format name (:asciidoc, :markdown,
          # :latex, ...); includes resolve against +base_dir+ when asked.
          def parse(source, format: :asciidoc, base_dir: nil,
                    resolve_includes: false, docfile: nil,
                    literal_note_recovery: true, handoff: false)
            adapter = adapter_for(format)
            handoff_options = {
              source: source, format: format, base_dir: base_dir,
              resolve_includes: resolve_includes, docfile: docfile,
              literal_note_recovery: literal_note_recovery,
            }
            cached = ParseHandoff.fetch(**handoff_options)
            return cached if cached

            core = with_document_context(base_dir: base_dir, docfile: docfile) do
              source = preprocess_source(adapter, source)
              core = adapter.parse(
                source, format: format, base_dir: base_dir,
                        resolve_includes: resolve_includes, docfile: docfile,
                        literal_note_recovery: literal_note_recovery
              )
              postprocess_source(adapter, core)
            end
            return core unless handoff

            ParseHandoff.register(**handoff_options, model: core)
          end

          # Parse a single inline text run (an inline table cell body or a
          # title): no include resolution, no paired AsciiDoc parse model.
          # The caller checks the text has no block structure first.
          # The caller has already established the text is a single inline
          # run with no block directive or macro (no leading attribute list
          # or attribute entry, no `::` macro), so the plugin source hooks
          # have nothing to expand and their per-document processors are not
          # started.
          def parse_inline(source, format: :asciidoc)
            adapter_for(format).parse_inline(source)
          end

          # The adapter serving +format+: the one that declared the name,
          # else the generic Ceradoc parse.
          def adapter_for(format)
            load_adapters
            ADAPTERS.fetch(format.to_s.downcase, Format)
          end

          # The document context of the source parse currently running on
          # this thread/fiber, or nil outside a source parse. Source
          # preprocessors read it; Ceradoc's own parse of an included file
          # runs inside the same context.
          def document_context
            Thread.current[CONTEXT_KEY]
          end

          def with_document_context(base_dir: nil, docfile: nil,
                                    attributes: nil)
            previous = Thread.current[CONTEXT_KEY]
            Thread.current[CONTEXT_KEY] = Context.new(
              base_dir: base_dir, docfile: docfile, attributes: attributes
            )
            yield
          ensure
            Thread.current[CONTEXT_KEY] = previous
          end

          # Every adapter autoloads; loading registers its format names.
          private

          def load_adapters
            constants(false).each do |name|
              const_get(name) if autoload?(name)
            end
          end

          # The AsciiDoc adapter parses the format module directly (it needs
          # the AsciiDoc parse model as well as the CoreModel), so the
          # generic Ceradoc before_parse hook is invoked here; the generic
          # Format adapter reaches Ceradoc.parse, which invokes it itself.
          # Included files invoke the hook in the AsciiDoc include parse
          # resolver, or in Ceradoc.parse when Ceradoc parses the include.
          def preprocess_source(adapter, source)
            return source unless adapter <= AsciiDoc
            source = ::Ceradoc::Hooks.invoke(:before_parse, source,
                                              format: :asciidoc) if
              defined?(::Ceradoc::Hooks)
            AsciiDoc.strip_empty_directive_open_blocks(source)
          end

          # Preprocessors registered after the plugin source hooks (the
          # nested structured-text output they leave) run through this
          # normalizer for both the main document and included files.
          def install_before_parse_normalizer!
            return if @before_parse_normalizer_installed
            return unless defined?(::Ceradoc::Hooks)

            ::Ceradoc::Hooks.register(
              :before_parse, priority: 10_000,
              name: "metanorma-source-normalize-empty-directive-blocks",
            ) do |text, format: nil, **|
              next text unless %w[asciidoc adoc ascii_doc].include?(
                format.to_s,
              )

              AsciiDoc.strip_empty_directive_open_blocks(text)
            end
            @before_parse_normalizer_installed = true
          end

          # The whole-document CoreModel is final after include resolution;
          # post-parse hooks run with +final: true+ so they can tell this
          # pass from Ceradoc's per-include after_parse hook (which carries
          # only +format+ and must leave the included fragment untouched).
          def postprocess_source(adapter, core)
            return core unless defined?(::Ceradoc::Hooks)
            return core unless adapter <= AsciiDoc

            ::Ceradoc::Hooks.invoke(:after_parse, core, format: :asciidoc,
                                                   final: true)
          end
        end

        autoload :AsciiDoc, "#{__dir__}/source/ascii_doc"
        autoload :Format, "#{__dir__}/source/format"
        autoload :Markdown, "#{__dir__}/source/markdown"
        autoload :Selagraph, "#{__dir__}/source/selagraph"

        # Resolve every adapter at load time and freeze the table: worker
        # Ractors read it, and may neither observe a mutable constant nor
        # autoload shared classes.
        load_adapters
        ADAPTERS.freeze
        install_before_parse_normalizer!
      end
    end
  end
end
