# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Builds CoreModel sections from Metanorma section models.
      class Sections
        HANDLERS = {
          "Metanorma::Standoc::Document::Sections::" \
          "ClauseSection" => :clause_section,
          "Metanorma::Standoc::Document::Sections::" \
          "AnnexSection" => :annex_section,
          "Metanorma::Standoc::Document::Sections::" \
          "TermsSection" => :terms_section,
          "Metanorma::Standoc::Document::Sections::" \
          "ContentSection" => :content_section,
          "Metanorma::Standoc::Document::Sections::" \
          "DefinitionSection" => :definition_section,
        }.freeze

        # Default headings for the preface slots when a preface section
        # carries no <title> of its own.
        SLOT_TITLES = {
          abstract: "Abstract",
          foreword: "Foreword",
          introduction: "Introduction",
          acknowledgements: "Acknowledgements",
          executivesummary: "Executive Summary",
        }.freeze

        SECTIONS_CONTAINER_NAMES = [
          "Metanorma::Standoc::Document::Sections::Sections",
        ].freeze
        private_constant :SECTIONS_CONTAINER_NAMES

        def initialize(writer)
          @writer = writer
        end

        def handlers
          HANDLERS.transform_values { |name| method(name) }
        end

        # Sections of the preface container, in document order.
        def preface(model)
          result = []
          Fields.each_child(model) do |child|
            next if child.is_a?(String)

            converted = @writer.convert_node(child, level: 1)
            next if converted.nil?

            apply_slot_title(converted, preface_slot(model, child))
            result.concat(Array(converted))
          end
          result
        end

        # Main body sections: either the `sections` container or a bare
        # section/collection of sections.
        def sections(model)
          result = []
          Array(model).each do |node|
            if container?(node)
              result.concat(content(node, 1))
            else
              result.concat(Array(convert(node, 1)))
            end
          end
          result
        end

        def annexes(annexes)
          sort_by_displayorder(Array(annexes)).flat_map do |node|
            Array(convert(node, 1))
          end
        end

        def convert(model, level)
          handler = @writer.section_handler(model)
          return nil unless handler

          handler.call(model, level)
        end

        def clause_section(model, level)
          section(model, level)
        end

        def annex_section(model, level)
          section(model, level, style: "appendix")
        end

        def content_section(model, level)
          section(model, level)
        end

        def terms_section(model, level)
          section(model, level)
        end

        def definition_section(model, level)
          section(model, level)
        end

        private

        def section(model, level, style: nil)
          element = Ceradoc::CoreModel::SectionElement.new(
            id: Fields.anchor_id(model),
            level: level,
            title: title_text(model),
            children: content(model, level + 1),
          )
          element.attributes = metadata(style) if style
          element
        end

        def content(model, level)
          result = []
          Fields.each_child(model) do |child|
            next if child.is_a?(String)
            next if @writer.metadata?(model, child) ||
              @writer.presentation?(child)

            converted = @writer.convert_node(child, level: level)
            result.concat(Array(converted)) unless converted.nil?
          end
          result
        end

        def title_text(model)
          title = Fields.fetch(model, :title)
          text = Inlines.squeeze(@writer.text_of(title))
          text.empty? ? nil : text
        end

        def metadata(style)
          entry = Ceradoc::CoreModel::MetadataEntry.new(key: "style",
                                                        value: style)
          Ceradoc::CoreModel::Metadata.new(entries: [entry])
        end

        def container?(node)
          return false unless node.is_a?(Lutaml::Model::Serializable)

          # Walk the ancestry: a flavor's body container subclasses the
          # Standoc Sections container (e.g. IETF's IetfSections).
          node.class.ancestors.any? do |ancestor|
            SECTIONS_CONTAINER_NAMES.include?(ancestor.name)
          end
        end

        def apply_slot_title(section, slot)
          return unless slot
          return unless section.is_a?(Ceradoc::CoreModel::SectionElement)
          return unless section.title.to_s.empty?

          section.title = SLOT_TITLES[slot]
        end

        def preface_slot(model, child)
          SLOT_TITLES.each_key do |slot|
            value = Fields.fetch(model, slot)
            next unless value.is_a?(Lutaml::Model::Serializable)
            return slot if value.equal?(child)
          end
          nil
        end

        def sort_by_displayorder(nodes)
          nodes.each_with_index.sort_by do |node, index|
            order = Fields.fetch(node, :displayorder)
            [order.nil? ? Float::INFINITY : order.to_i, index]
          end.map(&:first)
        end
      end
    end
  end
end
