# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        # The Selagraph source adapter: Ceradoc's Selagraph spoke parses the
        # document to the CoreModel, then the document-level metadata block
        # is normalised to the flat header attribute surface the Metanorma
        # builder and flavor read. Selagraph's prose layer is the CD3
        # AsciiDoc layer, so the CoreModel it produces is the same shape the
        # builder already consumes.
        class Selagraph < Format
          format_names :selagraph, :sel

          class << self
            def parse(source, format: nil, base_dir: nil,
                      resolve_includes: false, docfile: nil,
                      literal_note_recovery: true)
              core = ::Ceradoc.parse(source, format: :selagraph)
              core = normalize_core(core)
              core = resolve(core, base_dir) if resolve_includes && base_dir
              core
            end

            private

            # A Selagraph document-level metadata block becomes both
            # `meta.<key>` (the Selagraph reference path) and `<key>` (the
            # CoreModel header attribute the Metanorma builder reads). This
            # adapter is the Metanorma boundary, so it fills in the fallback
            # for metadata written before the Ceradoc transform added the
            # flat alias, and maps the Selagraph `locale` to `language`.
            def normalize_core(core)
              return core unless core.is_a?(::Ceradoc::CoreModel::DocumentElement)

              normalize_document_frame(core)
              normalize_nodes(core)
              core
            end

            def normalize_document_frame(core)
              attributes = core.attributes
              unless attributes.is_a?(::Ceradoc::CoreModel::Metadata)
                attributes = ::Ceradoc::CoreModel::Metadata.new
                core.attributes = attributes
              end
              entries = Array(attributes.entries)
              present = entries.to_h { |entry| [entry.key.to_s, entry.value] }
              entries.each do |entry|
                key = entry.key.to_s
                next unless key.start_with?('meta.')

                flat = key.delete_prefix('meta.')
                next if present.key?(flat)

                attributes[flat] = entry.value
                present[flat] = entry.value
              end
              if present['language'].nil? && present['locale']
                attributes['language'] = present['locale']
              end
              # The document frame's declaration attributes (`use` and
              # `use.from.*`) have no CoreModel header meaning; keep them as
              # metadata and clear the element-attribute list the builder
              # rejects on structural nodes.
              Array(core.element_attributes).each do |attribute|
                attributes["selagraph.#{attribute.name}"] = attribute.value
              end
              core.element_attributes = []
            end

            # Selagraph sections carry their semantic type in the
            # declaration's `type:` element attribute, while the Metanorma
            # builder reads a section's CoreModel `attributes` metadata
            # (`type`, `obligation`, `level`) and rejects element attributes
            # on structural nodes. Move the section declarations to the
            # metadata keys the builder consumes; the syntax-neutral
            # document-profile label (`scope`, `clause`, `annex`, …) is the
            # section `type`.
            def normalize_nodes(node)
              return unless node.is_a?(::Ceradoc::CoreModel::Base)

              if node.is_a?(::Ceradoc::CoreModel::SectionElement)
                normalize_section_attributes(node)
              else
                normalize_inline_attributes(node)
              end
              node.class.attributes.each_key do |name|
                next if name == :attributes

                value = node.public_send(name)
                case value
                when ::Ceradoc::CoreModel::Base
                  normalize_nodes(value)
                when Array
                  value.each { |child| normalize_nodes(child) }
                end
              end
            end

            def normalize_section_attributes(node)
              attributes = metadata_of(node)
              Array(node.element_attributes).each do |attribute|
                name = attribute.name.to_s
                value = attribute.value.to_s
                case name
                when 'type'
                  label = node.document_profile
                  label = value.split('.').last if label.nil? || label.empty?
                  attributes['type'] ||= label unless label.empty?
                when 'obligation', 'level', 'style', 'role', 'lang'
                  attributes[name] = value
                when 'unnumbered'
                  attributes[name] = value
                end
              end
              node.element_attributes = []
            end

            # The Selagraph spoke attaches its declarations and typed-node
            # markers to the CoreModel nodes it builds. The Metanorma builder
            # accepts element attributes only on the block and span node
            # classes that read them; on the other inline nodes they carry
            # no builder meaning (the stem's `surface` is already its
            # `stem_type`, the footnote's marker is its class), so move that
            # meaning to the typed field and clear the attribute list.
            def normalize_inline_attributes(node)
              attributes = Array(node.element_attributes)
              return if attributes.empty?
              return if builder_supports_element_attributes?(node, attributes)

              attributes.each do |attribute|
                next unless attribute.name.to_s == 'surface'
                next unless node.respond_to?(:stem_type) &&
                  node.respond_to?(:stem_type=)
                next unless node.stem_type.to_s.empty?

                node.stem_type = attribute.value.to_s
              end
              node.element_attributes = []
            end

            def builder_supports_element_attributes?(node, attributes)
              [
                ::Ceradoc::CoreModel::SpanElement,
                ::Ceradoc::CoreModel::Block,
                ::Ceradoc::CoreModel::BibliographyEntry,
                ::Ceradoc::CoreModel::DefinitionList,
                ::Ceradoc::CoreModel::Image,
                ::Ceradoc::CoreModel::ListBlock,
                ::Ceradoc::CoreModel::Table,
                ::Ceradoc::CoreModel::TableCell,
                ::Ceradoc::CoreModel::TableRow,
              ].any? { |klass| node.is_a?(klass) } ||
                (node.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                  attributes.all? { |attribute| attribute.name.to_s == 'link-autolink' }) ||
                (node.is_a?(::Ceradoc::CoreModel::CrossReferenceElement) &&
                  attributes.all? { |attribute| attribute.name.to_s == 'explicit-display' })
            end

            def metadata_of(node)
              attributes = node.attributes
              return attributes if attributes.is_a?(::Ceradoc::CoreModel::Metadata)

              attributes = ::Ceradoc::CoreModel::Metadata.new
              node.attributes = attributes
              attributes
            end
          end
        end
      end
    end
  end
end
