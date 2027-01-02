# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Orchestrates the bridge: turns a Metanorma typed document model into
      # a ceradoc CoreModel document and hands it to ceradoc's AsciiDoc
      # serializer.
      #
      # All CoreModel constants are resolved at call time because ceradoc is
      # loaded lazily by #to_adoc.
      class Writer
        # Heading/caption/presentation fields, not body content: a
        # document-order walk over a model yields them beside its blocks.
        METADATA_ATTRIBUTES = %i[
          title fmt_title variant_title fmt_xref_label fmt_source
          fmt_ladl_label_data fmt_annotation_start fmt_annotation_end
          fmt_name name
        ].freeze
        private_constant :METADATA_ATTRIBUTES

        attr_reader :inlines

        def initialize(root_model, **options)
          @root = root_model
          @options = options
          build_builders
          build_registries
        end

        def to_adoc
          require "ceradoc"
          # The AsciiDoc frontend may be provided by the standalone
          # ceradoc-adoc gem, which registers the :asciidoc format on load,
          # rather than only being autoloaded by Ceradoc itself. Load it
          # explicitly so serialization never sees an unregistered format.
          require "ceradoc/asciidoc" unless defined?(Ceradoc::AsciiDoc)
          BibliographySerializerCompat.install!
          Ceradoc.serialize(document, to: :asciidoc)
        end

        # Builds the CoreModel document for the root model.
        def document
          document = Ceradoc::CoreModel::DocumentElement.new
          header = Header.new(@inlines, Fields.fetch(@root, :bibdata), @options)
          document.title = header.title
          entries = header.entries
          document.attributes = metadata(entries) unless entries.empty?
          document.children = body_children
          document
        end

        # Converts any child node: a section model becomes a section, any
        # other model a block.
        def convert_node(node, level:)
          handler = @section_registry.lookup(node.class)
          return handler.call(node, level) if handler

          convert_block(node)
        end

        def convert_block(node)
          handler = @block_registry.lookup(node.class)
          return handler.call(node) if handler
          return text_paragraph(node) if presentation?(node)

          nil
        end

        # Converts a model's mixed content to CoreModel inline nodes in
        # document order: text runs become TextContent, elements become
        # inline CoreModel elements (unknown ones reduce to their text).
        def inline_nodes(container)
          result = []
          Fields.each_child(container) do |child|
            result << if child.is_a?(String)
                        Ceradoc::CoreModel::TextContent.new(text: child)
                      else
                        convert_inline(child)
                      end
          end
          result
        end

        def convert_inline(node)
          handler = @inline_registry.lookup(node.class)
          return handler.call(node) if handler

          Ceradoc::CoreModel::TextContent.new(text: text_of(node))
        end

        # Converts the block-level children of an ordered container,
        # skipping headings/captions/presentation layers.
        def block_children(container)
          result = []
          Fields.each_child(container) do |child|
            next if child.is_a?(String)
            next if metadata?(container, child) || presentation?(child)

            converted = convert_block(child)
            result.concat(Array(converted)) unless converted.nil?
          end
          result
        end

        def text_of(node)
          @inlines.text_of(node)
        end

        # Caption text of a block from its `name` / `fmt_name` children.
        def caption(node)
          %i[name fmt_name].each do |name|
            value = Fields.fetch(node, name)
            next if value.nil?

            text = Inlines.squeeze(text_of(value))
            return text unless text.empty?
          end
          nil
        end

        def each_child(node, &)
          Fields.each_child(node, &)
        end

        def section_handler(node)
          @section_registry.lookup(node.class)
        end

        def block_handler(node)
          @block_registry.lookup(node.class)
        end

        def metadata?(container, child)
          METADATA_ATTRIBUTES.any? do |name|
            next false unless container.class.attributes.key?(name)

            Array(container.public_send(name)).any? do |value|
              value.equal?(child)
            end
          end
        end

        # Presentation-only Fmt* elements (rendered counterparts of semantic
        # elements) carry text, not structure, in the AsciiDoc output.
        def presentation?(node)
          node.class.name.to_s.include?("::Fmt")
        end

        private

        def build_builders
          @inlines = Inlines.new(self)
          @blocks = Blocks.new(self)
          @tables = Tables.new(self)
          @lists = Lists.new(self)
          @sections = Sections.new(self)
          @bibliography = Bibliography.new(self)
        end

        def build_registries
          @inline_registry = Registry.new.merge(@inlines.handlers)
          @section_registry = Registry.new.merge(@sections.handlers)
          @block_registry = Registry.new
          [@blocks, @tables, @lists, @bibliography].each do |builder|
            @block_registry.merge(builder.handlers)
          end
        end

        def body_children
          preface_children + section_children + annex_children +
            bibliography_children
        end

        def preface_children
          preface = Fields.fetch(@root, :preface)
          preface ? @sections.preface(preface) : []
        end

        def section_children
          sections = Fields.fetch(@root, :sections)
          sections ? @sections.sections(sections) : []
        end

        def annex_children
          @sections.annexes(Fields.array(@root, :annex))
        end

        def bibliography_children
          bibliography = Fields.fetch(@root, :bibliography)
          bibliography ? @bibliography.from_bibliography(bibliography) : []
        end

        def metadata(entries)
          Ceradoc::CoreModel::Metadata.new(
            entries: entries.map do |key, value|
              Ceradoc::CoreModel::MetadataEntry.new(key: key, value: value)
            end,
          )
        end

        def text_paragraph(node)
          text = text_of(node)
          return nil if Inlines.squeeze(text).empty?

          Ceradoc::CoreModel::ParagraphBlock.new(
            children: [Ceradoc::CoreModel::TextContent.new(text: text)],
          )
        end
      end
    end
  end
end
