# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Builds CoreModel bibliography entries from Metanorma references
      # section models.
      class Bibliography
        HANDLERS = {
          "Metanorma::Standoc::Document::Sections::" \
          "StandardReferencesSection" => :references_section,
          "Metanorma::Document::Components::Sections::" \
          "ReferencesSection" => :references_section,
        }.freeze

        def initialize(writer)
          @writer = writer
        end

        def handlers
          HANDLERS.transform_values { |name| method(name) }
        end

        # Expands a <bibliography> wrapper into its references sections.
        def from_bibliography(model)
          result = []
          Fields.each_child(model) do |child|
            next if child.is_a?(String)
            next if @writer.metadata?(model, child) ||
              @writer.presentation?(child)

            converted = @writer.convert_block(child)
            result.concat(Array(converted)) unless converted.nil?
          end
          result
        end

        def references_section(model)
          entries = Fields.array(model, :references)
          Ceradoc::CoreModel::Bibliography.new(
            id: Fields.anchor_id(model),
            title: title_text(model),
            entries: entries.map { |item| entry(item) },
          )
        end

        private

        def title_text(model)
          text = Inlines.squeeze(@writer.text_of(Fields.fetch(model, :title)))
          text.empty? ? nil : text
        end

        def entry(item)
          Ceradoc::CoreModel::BibliographyEntry.new(
            anchor_name: Fields.anchor_id(item),
            document_id: document_id(item),
            ref_text: ref_text(item),
          )
        end

        def document_id(item)
          identifiers = Fields.array(item, :docidentifier)
          return nil if identifiers.empty?

          Fields.fetch(choose_identifier(identifiers), :id).to_s
        end

        def choose_identifier(identifiers)
          primary = identifiers.find do |identifier|
            Fields.fetch(identifier, :primary) == true
          end
          primary || identifiers.find { |id| other_type?(id) } ||
            identifiers.first
        end

        def other_type?(identifier)
          Fields.fetch(identifier, :type).to_s != "metanorma"
        end

        def ref_text(item)
          formatted_ref_text(item) || title_ref_text(item) ||
            docnumber_ref(item)
        end

        def formatted_ref_text(item)
          formatted = Fields.fetch(item, :formatted_ref)
          formatted ? nonempty_text(formatted) : nil
        end

        def title_ref_text(item)
          titles = Fields.array(item, :title).filter_map do |title|
            nonempty_text(title)
          end
          titles.empty? ? nil : titles.join(" ")
        end

        def docnumber_ref(item)
          number = Fields.fetch(item, :docnumber)
          number.to_s.empty? ? nil : number.to_s
        end

        def nonempty_text(node)
          text = Inlines.squeeze(@writer.text_of(node))
          text.empty? ? nil : text
        end
      end
    end
  end
end
