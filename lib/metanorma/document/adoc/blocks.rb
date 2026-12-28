# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Builds CoreModel block elements from Metanorma block models.
      class Blocks
        HANDLERS = {
          "Metanorma::Document::Components::Paragraphs::" \
          "ParagraphBlock" => :paragraph,
          "Metanorma::Document::Components::Blocks::" \
          "NoteBlock" => :note,
          "Metanorma::Document::Components::MultiParagraph::" \
          "AdmonitionBlock" => :admonition,
          "Metanorma::Document::Components::AncillaryBlocks::" \
          "ExampleBlock" => :example,
          "Metanorma::Document::Components::MultiParagraph::" \
          "QuoteBlock" => :quote,
          "Metanorma::Document::Components::AncillaryBlocks::" \
          "FormulaBlock" => :formula,
          "Metanorma::Document::Components::AncillaryBlocks::" \
          "SourcecodeBlock" => :sourcecode,
          "Metanorma::Document::Components::AncillaryBlocks::" \
          "LiteralBlock" => :literal,
          "Metanorma::Document::Components::AncillaryBlocks::" \
          "FigureBlock" => :figure,
        }.freeze

        # AsciiDoc's own admonition types; any other Metanorma admonition
        # type has no CoreModel counterpart and falls back to a note.
        ADMONITION_TYPES = %w[note tip warning caution important].freeze

        def initialize(writer)
          @writer = writer
        end

        def handlers
          HANDLERS.transform_values { |name| method(name) }
        end

        def paragraph(model)
          Ceradoc::CoreModel::ParagraphBlock.new(
            id: Fields.anchor_id(model),
            children: @writer.inline_nodes(model),
          )
        end

        def note(model)
          Ceradoc::CoreModel::AnnotationBlock.new(
            id: Fields.anchor_id(model),
            annotation_type: "note",
            children: @writer.block_children(model),
          )
        end

        def admonition(model)
          type = Fields.fetch(model, :type).to_s.downcase
          type = "note" unless ADMONITION_TYPES.include?(type)
          Ceradoc::CoreModel::AnnotationBlock.new(
            id: Fields.anchor_id(model),
            annotation_type: type,
            children: @writer.block_children(model),
          )
        end

        def example(model)
          Ceradoc::CoreModel::ExampleBlock.new(
            id: Fields.anchor_id(model),
            title: @writer.caption(model),
            children: @writer.block_children(model),
          )
        end

        def quote(model)
          Ceradoc::CoreModel::QuoteBlock.new(
            id: Fields.anchor_id(model),
            children: @writer.block_children(model),
          )
        end

        def formula(model)
          stem = Fields.fetch(model, :stem)
          language, source = @writer.inlines.stem_parts(stem)
          Ceradoc::CoreModel::StemBlock.new(
            id: Fields.anchor_id(model),
            title: @writer.caption(model),
            language: language == "asciimath" ? "asciimath" : "latex",
            content: source,
          )
        end

        def sourcecode(model)
          Ceradoc::CoreModel::SourceBlock.new(
            id: Fields.anchor_id(model),
            title: @writer.caption(model),
            language: Fields.fetch(model, :lang),
            content: sourcecode_text(model),
          )
        end

        def literal(model)
          Ceradoc::CoreModel::LiteralBlock.new(
            id: Fields.anchor_id(model),
            title: @writer.caption(model),
            content: @writer.text_of(model),
          )
        end

        def figure(model)
          image = Fields.fetch(model, :image)
          src = figure_source(model, image)
          return nil if src.to_s.empty?

          Ceradoc::CoreModel::Image.new(
            src: src,
            alt: image ? Fields.fetch(image, :alt) : nil,
            title: @writer.caption(model),
            width: figure_dimension(model, image, :width),
            height: figure_dimension(model, image, :height),
          )
        end

        private

        def figure_source(model, image)
          src = image ? Fields.fetch(image, :source) : nil
          src.to_s.empty? ? Fields.fetch(model, :source) : src
        end

        def figure_dimension(model, image, name)
          Fields.fetch(model, name) ||
            (image ? Fields.fetch(image, name) : nil)
        end

        def sourcecode_text(model)
          body = Fields.fetch(model, :body)
          if body && body.class.name.end_with?("SourcecodeBody")
            body.decoded_content
          else
            Fields.fetch(model, :content).to_s
          end
        end
      end
    end
  end
end
