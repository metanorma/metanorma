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

          # Selagraph model modules that name a Metanorma flavor when a
          # document imports its profile with `use <flavor> from "<path>.selm"`.
          FLAVOR_MODULES = {
            'iso-standard' => 'iso',
            'iso' => 'iso',
            'iho' => 'iho',
            'bipm' => 'bipm',
            'pdfa' => 'pdfa',
            'generic' => 'generic',
          }.freeze

          class << self
            def parse(source, format: nil, base_dir: nil,
                      resolve_includes: false, docfile: nil,
                      literal_note_recovery: true)
              core = ::Ceradoc.parse(source, format: :selagraph)
              core = resolve(core, base_dir) if resolve_includes && base_dir
              normalize_core(core)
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
              normalize_bibliography_sections(core)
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
                if key.start_with?('meta.')
                  flat = key.delete_prefix('meta.')
                  next if present.key?(flat)

                  value = unquote(entry.value)
                  attributes[flat] = value
                  present[flat] = value
                elsif present.key?("meta.#{key}")
                  value = unquote(entry.value)
                  attributes[key] = value
                  present[key] = value
                end
              end
              if present['language'].nil? && present['locale']
                attributes['language'] = unquote(present['locale'])
              end
              # The document frame's declaration attributes (`use` and
              # `use.from.*`) have no CoreModel header meaning; keep them as
              # metadata and clear the element-attribute list the builder
              # rejects on structural nodes. The canonical `bibdata` and
              # `document` blocks are also projected to the flat header
              # attributes the Metanorma builder reads.
              Array(core.element_attributes).each do |attribute|
                name = attribute.name.to_s
                if name == 'use' && attributes['mn-document-class'].nil?
                  flavor = flavor_for_module(attribute.value)
                  attributes['mn-document-class'] = flavor if flavor
                end
                map_document_config_attribute(name, unquote(attribute.value),
                                              attributes)
                attributes["selagraph.#{name}"] = attribute.value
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
            def flavor_for_module(module_name)
              name = module_name.to_s.strip
              return nil if name.empty?

              name = name.delete_prefix('metanorma-')
              FLAVOR_MODULES[name]
            end

            def map_document_config_attribute(name, value, attributes)
              case name
              when /\Aconfig\.document\.(.+)\z/
                key = Regexp.last_match(1)
                attributes[key] = value unless value.empty?
              when /\Aconfig\.bibdata\.(.+)\z/
                map_bibdata_attribute(Regexp.last_match(1), value, attributes)
              end
            end

            def map_bibdata_attribute(path, value, attributes)
              key = case path
                    when 'docnumber', 'identifier.docnumber' then 'docnumber'
                    when 'partnumber', 'identifier.partnumber' then 'partnumber'
                    when 'edition', 'identifier.edition' then 'edition'
                    when 'identifier.type' then nil
                    when 'language' then 'language'
                    when 'script' then 'script'
                    when 'date' then 'revdate'
                    when 'ext.doctype', 'doctype' then 'doctype'
                    when 'ext.tcDocumentNumber', 'tc-document-number' then 'tc-docnumber'
                    when 'ext.draft' then 'draft'
                    when 'status.stage' then 'docstage'
                    when 'status.substage' then 'docsubstage'
                    end
              return if key.nil? || value.empty?

              attributes[key] ||= value
            end

            def normalize_nodes(node, inline_cache = {})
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
                  normalize_nodes(value, inline_cache)
                when Array
                  changed = value.any? do |child|
                    child.is_a?(::Ceradoc::CoreModel::TypedBlock)
                  end
                  converted = value.flat_map do |child|
                    if child.is_a?(::Ceradoc::CoreModel::TypedBlock)
                      typed_block_to_core(child, inline_cache)
                    else
                      normalize_nodes(child, inline_cache)
                      [child]
                    end
                  end
                  node.public_send("#{name}=", converted) if changed
                end
              end
            end

            # A section whose children are bibliography entries (the model
            # fill-in `relaton.bibliographic-item` blocks) becomes the
            # CoreModel Bibliography node the Metanorma builder consumes.
            def normalize_bibliography_sections(node)
              return unless node.is_a?(::Ceradoc::CoreModel::Base)

              node.class.attributes.each_key do |name|
                next if name == :attributes

                value = node.public_send(name)
                next unless value.is_a?(Array)

                changed = false
                converted = value.map do |child|
                  if child.is_a?(::Ceradoc::CoreModel::SectionElement)
                    normalize_bibliography_sections(child)
                    replacement = normalize_bibliography_section(child)
                    next child if replacement.equal?(child)

                    changed = true
                    replacement
                  else
                    normalize_bibliography_sections(child)
                    child
                  end
                end
                node.public_send("#{name}=", converted) if changed
              end
            end

            def normalize_bibliography_section(section)
              children = Array(section.children)
              entries = children.grep(::Ceradoc::CoreModel::BibliographyEntry)
              return section if entries.empty?

              others = children.reject do |child|
                child.is_a?(::Ceradoc::CoreModel::BibliographyEntry) ||
                  child.is_a?(::Ceradoc::CoreModel::CommentLine) ||
                  child.is_a?(::Ceradoc::CoreModel::CommentBlock)
              end
              if others.empty?
                return ::Ceradoc::CoreModel::Bibliography.new(
                  id: section.id,
                  title: section.title,
                  level: section.level,
                  entries: entries,
                )
              end
              section.children = group_bibliography_entries(children)
              section
            end

            def group_bibliography_entries(children)
              result = []
              bucket = []
              flush = lambda do
                next if bucket.empty?

                result << ::Ceradoc::CoreModel::Bibliography.new(entries: bucket)
                bucket = []
              end
              children.each do |child|
                if child.is_a?(::Ceradoc::CoreModel::BibliographyEntry)
                  bucket << child
                else
                  flush.call
                  result << child
                end
              end
              flush.call
              result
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

              if node.is_a?(::Ceradoc::CoreModel::StemElement) &&
                  node.stem_type.to_s.empty?
                surface = attributes.find do |attribute|
                  attribute.name.to_s == 'surface'
                end
                node.stem_type = surface.value.to_s if surface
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

            # Lower the typed blocks of the Selagraph syntax v2 model fill-in
            # to the syntax-neutral CoreModel block classes the Metanorma
            # builder consumes. Only the forms with a CoreModel counterpart
            # are lowered; an unrecognised typed block stays a TypedBlock.
            def typed_block_to_core(block, inline_cache)
              case block.type_name.to_s
              when 'admonition'
                [typed_admonition(block, inline_cache)]
              when 'math.formula'
                [typed_formula(block)]
              when 'code'
                [typed_source_code(block)]
              when 'quote'
                [typed_quote(block, inline_cache)]
              when 'image'
                [typed_image(block)]
              when 'figure'
                typed_figure(block, inline_cache)
              when 'table'
                typed_table(block, inline_cache)
              when 'definition'
                typed_definition(block, inline_cache)
              when 'annotation.change'
                [typed_change_annotation(block, inline_cache)]
              when 'relaton.bibliographic-item'
                [typed_bibliographic_entry(block)]
              when 'glossarist.concept'
                [typed_concept(block, inline_cache)]
              when 'address'
                typed_address(block, inline_cache)
              else
                [block]
              end
            end

            def typed_admonition(block, inline_cache)
              ::Ceradoc::CoreModel::AnnotationBlock.new(
                annotation_type: unquote(typed_entry_value(block, 'kind')) || 'note',
                id: unquote(typed_entry_value(block, 'id')),
                title: unquote(typed_entry_value(block, 'title')),
                source_line: block.source_line,
                children: typed_block_body_blocks(block, inline_cache),
              )
            end

            def typed_formula(block)
              ::Ceradoc::CoreModel::StemBlock.new(
                content: typed_block_body_text(block),
                language: unquote(typed_entry_value(block, 'surface')) || 'asciimath',
                id: unquote(typed_entry_value(block, 'id')),
                title: unquote(typed_entry_value(block, 'title')),
                source_line: block.source_line,
              )
            end

            def typed_source_code(block)
              ::Ceradoc::CoreModel::SourceBlock.new(
                content: typed_block_body_text(block),
                language: unquote(typed_entry_value(block, 'surface')),
                id: unquote(typed_entry_value(block, 'id')),
                title: unquote(typed_entry_value(block, 'title')),
                source_line: block.source_line,
              )
            end

            def typed_quote(block, inline_cache)
              source = unquote(typed_entry_value(block, 'source')).to_s
              source = source.delete_prefix('#')
              locality = unquote(typed_entry_value(block, 'locality')).to_s
              citation = [source, locality].reject(&:empty?).join(', ')
              ::Ceradoc::CoreModel::QuoteBlock.new(
                attribution: unquote(typed_entry_value(block, 'author')) ||
                  unquote(typed_entry_value(block, 'attribution')),
                language: citation.empty? ? nil : citation,
                id: unquote(typed_entry_value(block, 'id')),
                title: unquote(typed_entry_value(block, 'title')),
                source_line: block.source_line,
                children: typed_block_body_blocks(block, inline_cache),
              )
            end

            def typed_image(block)
              source = unquote(typed_entry_value(block, 'path')) ||
                unquote(typed_entry_value(block, 'src')) ||
                unquote(typed_entry_value(block, 'target'))
              title = unquote(typed_entry_value(block, 'title')) ||
                unquote(typed_entry_value(block, 'caption'))
              ::Ceradoc::CoreModel::Image.new(
                src: source,
                alt: unquote(typed_entry_value(block, 'alt')),
                caption: title,
                id: unquote(typed_entry_value(block, 'id')),
                title: title,
                source_line: block.source_line,
              )
            end

            def typed_figure(block, inline_cache)
              nested = Array(block.body).grep(::Ceradoc::CoreModel::TypedBlock)
              image = nested.find { |item| item.type_name.to_s == 'image' }
              if image
                title = unquote(typed_entry_value(block, 'title'))
                source = unquote(typed_entry_value(image, 'path')) ||
                  unquote(typed_entry_value(image, 'src')) ||
                  unquote(typed_entry_value(image, 'target'))
                return [::Ceradoc::CoreModel::Image.new(
                  src: source,
                  alt: unquote(typed_entry_value(image, 'alt')),
                  caption: title,
                  id: unquote(typed_entry_value(block, 'id')),
                  title: title,
                  source_line: block.source_line,
                )]
              end
              [::Ceradoc::CoreModel::ExampleBlock.new(
                id: unquote(typed_entry_value(block, 'id')),
                title: unquote(typed_entry_value(block, 'title')),
                source_line: block.source_line,
                children: typed_block_body_blocks(block, inline_cache),
              )]
            end

            def typed_table(block, inline_cache)
              header_rows = typed_entry_value(block, 'header-rows').to_i
              rows = []
              Array(block.body).each do |item|
                next unless item.is_a?(::Ceradoc::CoreModel::TypedLine)

                line = item.text.to_s.strip
                next unless line.start_with?('|')

                cells = line.delete_prefix('|').delete_suffix('|').split('|', -1)
                rows << ::Ceradoc::CoreModel::TableRow.new(
                  header: rows.size < header_rows,
                  cells: cells.map do |cell|
                    text = cell.strip
                    content, children = typed_inline(text, inline_cache)
                    ::Ceradoc::CoreModel::TableCell.new(
                      content: content,
                      children: children,
                    )
                  end,
                )
              end
              [::Ceradoc::CoreModel::Table.new(
                id: unquote(typed_entry_value(block, 'id')),
                title: unquote(typed_entry_value(block, 'title')),
                source_line: block.source_line,
                rows: rows,
              )]
            end

            def typed_definition(block, inline_cache)
              term = unquote(typed_entry_value(block, 'term')).to_s
              definition = unquote(typed_entry_value(block, 'definition')).to_s
              term_content, term_children = typed_inline(term, inline_cache)
              def_content, def_children = typed_inline(definition, inline_cache)
              item = ::Ceradoc::CoreModel::DefinitionItem.new(
                term: term_content,
                definitions: [def_content],
                term_children: term_children,
                definition_children: def_children,
              )
              [::Ceradoc::CoreModel::DefinitionList.new(items: [item])]
            end

            def typed_change_annotation(block, inline_cache)
              annotation = ::Ceradoc::CoreModel::ReviewerBlock.new(
                id: unquote(typed_entry_value(block, 'id')),
                source_line: block.source_line,
                children: typed_block_body_blocks(block, inline_cache),
              )
              annotation.set_attr('reviewer', unquote(typed_entry_value(block, 'by')).to_s)
              annotation.set_attr('date', unquote(typed_entry_value(block, 'date')).to_s)
              annotation.set_attr('type', unquote(typed_entry_value(block, 'kind')).to_s)
              visibility = unquote(typed_entry_value(block, 'visibility')).to_s
              annotation.set_attr('visibility', visibility) unless visibility.empty?
              annotation
            end

            def typed_bibliographic_entry(block)
              id = unquote(typed_entry_value(block, 'id')).to_s
              title = unquote(typed_entry_value(block, 'title')).to_s
              formatted = unquote(typed_entry_value(block, 'formattedref')).to_s
              identifier = typed_entry(block, 'identifier')
              document_id = bibliographic_document_id(identifier) || id
              ::Ceradoc::CoreModel::BibliographyEntry.new(
                anchor_name: id,
                document_id: document_id,
                ref_text: formatted.empty? ? title : formatted,
              )
            end

            def bibliographic_document_id(identifier)
              return nil if identifier.nil?

              number = unquote(typed_nested_value(identifier, 'docnumber')).to_s
              return nil if number.empty?

              prefix = if typed_nested_value(identifier, 'type').to_s.include?('iso')
                         'ISO '
                       else
                         ''
                       end
              part = unquote(typed_nested_value(identifier, 'partnumber')).to_s
              number = "#{number}-#{part}" unless part.empty?
              year = unquote(typed_nested_value(identifier, 'year')).to_s
              year.empty? ? "#{prefix}#{number}" : "#{prefix}#{number}:#{year}"
            end

            def typed_concept(block, inline_cache)
              id = unquote(typed_entry_value(block, 'id')).to_s
              designations = typed_entries_for(block, 'designations').filter_map do |entry|
                text = unquote(typed_nested_value(entry, 'text')).to_s
                next if text.empty?

                [text, typed_nested_value(entry, 'normativeStatus').to_s]
              end
              preferred = designations.find { |_, status| status == 'preferred' } ||
                designations.first
              terms = designations.map(&:first).uniq
              term = preferred&.first || id
              definition = unquote(nested_content(typed_entry(block, 'definition'))).to_s
              notes = typed_entries_for(block, 'notes').map do |entry|
                unquote(nested_content(entry)).to_s
              end.reject(&:empty?)
              examples = typed_entries_for(block, 'examples').map do |entry|
                unquote(nested_content(entry)).to_s
              end.reject(&:empty?)
              definitions = [definition]
              definitions.concat(notes.map { |note| "Note: #{note}" })
              definitions.concat(examples.map { |example| "Example: #{example}" })
              definitions.reject!(&:empty?)
              definitions = [''] if definitions.empty?
              term_content, term_children = typed_inline(term, inline_cache)
              parsed_definitions = definitions.map do |text|
                typed_inline(text, inline_cache)
              end
              item = ::Ceradoc::CoreModel::DefinitionItem.new(
                term: term_content,
                terms: terms,
                definitions: parsed_definitions.map(&:first),
                term_children: term_children,
                definition_children: parsed_definitions.first&.last || [],
              )
              ::Ceradoc::CoreModel::DefinitionList.new(id: id, items: [item])
            end

            def typed_address(block, inline_cache)
              keys = %w[name street city state country email]
              lines = keys.filter_map do |key|
                value = unquote(typed_entry_value(block, key)).to_s
                value unless value.empty?
              end
              return [] if lines.empty?

              text = lines.join(', ')
              content, children = typed_inline(text, inline_cache)
              [::Ceradoc::CoreModel::ParagraphBlock.new(
                content: content,
                children: children,
                source_line: block.source_line,
              )]
            end

            def nested_content(entry)
              return nil if entry.nil?

              typed_nested_value(entry, 'content') ||
                typed_nested_value(entry, 'text') ||
                entry.value
            end

            def typed_block_body_blocks(block, inline_cache)
              blocks = []
              lines = []
              flush = lambda do
                next if lines.empty?

                blocks << typed_paragraph(lines.join("\n"), block, inline_cache)
                lines = []
              end
              Array(block.body).each do |item|
                case item
                when ::Ceradoc::CoreModel::TypedLine
                  if item.text.to_s.strip.empty?
                    flush.call
                  else
                    lines << item.text.to_s
                  end
                when ::Ceradoc::CoreModel::TypedBlock
                  flush.call
                  blocks.concat(typed_block_to_core(item, inline_cache))
                end
              end
              flush.call
              blocks
            end

            def typed_paragraph(text, block, inline_cache)
              content, children = typed_inline(text, inline_cache)
              ::Ceradoc::CoreModel::ParagraphBlock.new(
                content: content,
                children: children,
                source_line: block.source_line,
              )
            end

            def typed_inline(text, cache)
              return [text, []] if text.to_s.empty?

              cache[text] ||= begin
                synthetic = "~~ x\n\n#{text}\n"
                core = ::Ceradoc.parse(synthetic, format: :selagraph)
                section = Array(core.children).find do |child|
                  child.is_a?(::Ceradoc::CoreModel::SectionElement)
                end
                paragraph = section && Array(section.children).find do |child|
                  child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                end
                if paragraph
                  [paragraph.content.to_s, Array(paragraph.children)]
                else
                  [text, [::Ceradoc::CoreModel::TextContent.new(text: text)]]
                end
              rescue StandardError
                [text, [::Ceradoc::CoreModel::TextContent.new(text: text)]]
              end
            end

            def typed_block_body_text(block)
              lines = Array(block.body).filter_map do |item|
                item.text.to_s if item.is_a?(::Ceradoc::CoreModel::TypedLine)
              end
              lines.shift while lines.first&.strip&.empty?
              lines.pop while lines.last&.strip&.empty?
              lines.join("\n")
            end

            def typed_entry_value(block, key)
              entry = Array(block.entries).find { |item| item.key.to_s == key.to_s }
              entry&.value
            end
            def typed_entry(block, key)
              Array(block.entries).find { |item| item.key.to_s == key.to_s }
            end

            def typed_entries_for(block, key)
              Array(block.entries).select { |item| item.key.to_s == key.to_s }
            end

            def typed_nested_value(entry, key)
              child = Array(entry&.entries).find { |item| item.key.to_s == key.to_s }
              child&.value
            end

            def unquote(value)
              text = value.to_s
              return text if text.length < 2

              if (text.start_with?('"') && text.end_with?('"')) ||
                  (text.start_with?("'") && text.end_with?("'"))
                text[1...-1]
              else
                text
              end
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
