# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # The bibliography entry list the AsciiDoc CoreModel leaves as
          # literal paragraph text: a `[bibliography,heading=...]` section,
          # the entries after the first annotated entry of a bibliography
          # list, and the annotation lines of an entry the CoreModel split
          # into a separate paragraph after its Bibliography node.
          #
          # The list is rebuilt into the CoreModel Bibliography shape: each
          # `* [[[anchor,display]]]` paragraph becomes a BibliographyEntry
          # (anchor_name, document_id, ref_text). The entry's annotation
          # lines (`span:key[value]`) are preserved in source order on the
          # entry's `annotations` element attribute, one macro per line, for
          # the bibliography resolver to map onto the Relaton record fields;
          # text outside the annotations is the entry's ref_text. A
          # bibliography section becomes a Bibliography node, and a
          # Bibliography nested in a section is hoisted to the document body
          # (the builders read the document bibliography from there).
          class Bibliographies
            # A bibliography entry paragraph: the list marker, the
            # `[[[anchor]]]` or `[[[anchor,display]]]` marker, and the rest
            # of the paragraph (reference text and/or annotations).
            ENTRY_PARAGRAPH =
              /\A\s*[*+-]\s*\[\[\[([^,\]\n]+)(?:,([^\]\n]*))?\]\]\]\s*(.*)\z/m
            private_constant :ENTRY_PARAGRAPH

            # The start of one bibliography entry inside a paragraph that
            # holds several consecutive entries: the CoreModel may join
            # the entry lines with whitespace or nothing, so the marker is
            # matched at any whitespace/closing-bracket boundary.
            ENTRY_MARKER = /[*+-]\s*\[\[\[/.freeze
            private_constant :ENTRY_MARKER

            # A `span:key[value]` annotation macro.
            ANNOTATION_MACRO = /span:([^\s\[]+)\[([^\]]*)\]/
            private_constant :ANNOTATION_MACRO

            def self.apply(core, parsed = nil)
              new(parsed).apply(core)
              core
            end

            def initialize(parsed = nil)
              @parsed = parsed
            end

            def apply(core)
              walk(core)
              hoist(core)
            end

            private

            def walk(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| walk(child, seen) }
              elsif node.is_a?(Lutaml::Model::Serializable)
                normalize_bibliography_entries(node)
                WalkableAttributes.names(node.class).each do |name|
                  value = node.public_send(name)
                  if block_children?(value)
                    node.public_send(:"#{name}=", normalize_children(value))
                    walk(node.public_send(name), seen)
                  elsif value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
                    walk(value, seen)
                  end
                end
              end
            end

            # A bibliography entry the parser built itself carries an empty
            # string for a missing reference text; the CoreModel leaf uses
            # nil for absence, as the recovered entries below do.
            def normalize_bibliography_entries(node)
              return unless node.is_a?(::Ceradoc::CoreModel::Bibliography)

              Array(node.entries).each do |entry|
                entry.ref_text = nil if entry.ref_text.to_s.empty?
              end
            end

            def block_children?(value)
              value.is_a?(Array) && value.any? do |child|
                child.is_a?(::Ceradoc::CoreModel::Bibliography) ||
                  child.is_a?(::Ceradoc::CoreModel::SectionElement)
              end
            end

            def normalize_children(children)
              converted = children.map do |child|
                if child.is_a?(::Ceradoc::CoreModel::SectionElement)
                  section_bibliography(child) || child
                else
                  child
                end
              end
              absorb_paragraphs(converted)
            end

            # A section whose content is bibliography entry paragraphs (and
            # the annotation paragraphs that follow them) is the
            # bibliography section the CoreModel failed to classify. When
            # the whole section is entries it becomes a Bibliography node;
            # in a bibliography section with prose blocks around the entries
            # (a boilerplate paragraph, for instance) the entry paragraphs
            # are replaced by their BibliographyEntry nodes in place.
            def section_bibliography(section)
              children = Array(section.children)
              return unless children.any? do |child|
                child_bibliography_entries(child).any?
              end

              if all_bibliography_entries?(children)
                entries = []
                children.each do |child|
                  next if comment?(child)

                  found = child_bibliography_entries(child)
                  if found.any?
                    entries.concat(found)
                  elsif ignorable_bibliography_paragraph?(child)
                    next
                  else
                    append_annotations(entries.last, child)
                  end
                end
                return ::Ceradoc::CoreModel::Bibliography.new(
                  id: section.id, title: section.title, level: section.level,
                  entries: entries,
                )
              end
              return unless bibliography_style?(section)

              section.children = mixed_bibliography_children(children)
              section
            end

            def all_bibliography_entries?(children)
              entries = 0
              children.each do |child|
                next if comment?(child)
                return false unless child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

                if entry_paragraphs(child).any?
                  entries += 1
                elsif ignorable_bibliography_paragraph?(child)
                  next
                elsif annotation_paragraph?(child) && entries.positive?
                  next
                else
                  return false
                end
              end
              entries.positive?
            end

            def bibliography_style?(section)
              metadata_entries = Array(section.attributes&.entries)
              entry = metadata_entries.find do |item|
                item.is_a?(::Ceradoc::CoreModel::MetadataEntry) &&
                  item.key.to_s == "style"
              end
              %w[bibliography normative-references].include?(
                entry&.value.to_s,
              )
            end

            def mixed_bibliography_children(children)
              result = []
              current = nil
              children.each do |child|
                entries = child_bibliography_entries(child)
                if entries.any?
                  result.concat(entries)
                  current = entries.last
                elsif ignorable_bibliography_paragraph?(child)
                  current = nil
                  next
                elsif current && annotation_paragraph?(child)
                  append_annotations(current, child)
                else
                  current = nil
                  result << child
                end
              end
              result
            end

            def child_bibliography_entries(child)
              if child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                entry_paragraphs(child)
              elsif child.is_a?(::Ceradoc::CoreModel::DefinitionList)
                definition_list_entries(child)
              else
                []
              end
            end

            # A bibliography list whose trailing `::` AsciiDoc reads as a
            # definition list: every definition item text holds one or more
            # `* [[[anchor]]]` entries. The paired AsciiDoc parse model
            # keeps the original source ordering and markup of the item
            # (the CoreModel flattens it and drops the delimiter), so its
            # serialized source is the entry text; fall back to the
            # CoreModel text when the parse model is absent.
            def definition_list_entries(dl)
              items = Array(dl.items)
              parsed_items = parsed_definition_items(dl)
              paired = {}
              Pairing.pair(parsed_items, items).each do |source, target|
                paired[target] = source
              end
              items.each_with_index.flat_map do |item, index|
                text = definition_item_source(paired[item] || parsed_items[index],
                                              item)
                entry_line_chunks(text).filter_map do |chunk|
                  entry_from_text(chunk)
                end
              end
            end

            def definition_item_source(parsed_item, core_item)
              if parsed_item
                begin
                  require "ceradoc/asciidoc/serializer"
                  text = parsed_item.to_adoc.to_s
                  return text unless text.strip.empty?
                rescue LoadError, NoMethodError
                  nil
                end
              end
              definition_item_texts(core_item).join("\n")
            end

            def definition_item_texts(item)
              values = if item.respond_to?(:terms) && Array(item.terms).any?
                         Array(item.terms)
                       else
                         [item.respond_to?(:term) ? item.term : nil]
                       end
              values += Array(item.definitions) if
                item.respond_to?(:definitions)
              values.compact.map(&:to_s).reject(&:empty?)
            end

            def parsed_definition_items(dl)
              return [] unless @parsed

              parsed = parsed_definition_for(dl)
              parsed ? Array(parsed.items) : []
            end

            def parsed_definition_for(dl)
              @parsed_definitions ||= collect_parsed_definition_lists
              line = dl.respond_to?(:source_line) ? dl.source_line : nil
              line && @parsed_definitions.find { |node| node.source_line == line }
            end

            def collect_parsed_definition_lists
              out = []
              collect_parsed_nodes(@parsed,
                                   ::Ceradoc::AsciiDoc::Model::List::Definition,
                                   out)
              out
            end

            def collect_parsed_nodes(node, klass, out,
                                     seen = {}.compare_by_identity)
              return out if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| collect_parsed_nodes(child, klass, out, seen) }
              elsif node.is_a?(Lutaml::Model::Serializable)
                out << node if node.is_a?(klass)
                WalkableAttributes.names(node.class).each do |name|
                  value = node.public_send(name)
                  if value.is_a?(Array) ||
                      value.is_a?(Lutaml::Model::Serializable)
                    collect_parsed_nodes(value, klass, out, seen)
                  end
                end
              end
              out
            end

            # A blank paragraph, a bare `[bibliography]` attribute line, or a
            # malformed entry line the parser could not read as an entry is
            # not part of the reference list.
            def ignorable_bibliography_paragraph?(node)
              return false unless
                node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

              text = node.content.to_s.strip
              text.empty? || /\A\[bibliography(?:,[^\]]*)?\]\z/.match?(text) ||
                /\A[*+-]\s*\[\[\[/.match?(text)
            end

            # The paragraph siblings of a Bibliography node: an entry
            # paragraph is another entry of the list, an annotation-only
            # paragraph the annotations of the preceding entry.
            def absorb_paragraphs(children)
              result = []
              index = 0
              while index < children.length
                child = children[index]
                result << child
                index += 1
                next unless child.is_a?(::Ceradoc::CoreModel::Bibliography)

                index = absorb_bibliography_paragraphs(child, children, index)
              end
              result
            end

            def absorb_bibliography_paragraphs(bibliography, children, index)
              while index < children.length
                node = children[index]
                if comment?(node)
                  index += 1
                elsif node.is_a?(::Ceradoc::CoreModel::AnnotationBlock)
                  node.set_attr(
                    "biblio-after",
                    (Array(bibliography.entries).size - 1).to_s,
                  )
                  bibliography.children =
                    Array(bibliography.children) + [node]
                  index += 1
                elsif node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                  entries = entry_paragraphs(node)
                  if entries.any?
                    entries.each { |entry| add_entry(bibliography, entry) }
                    index += 1
                  elsif ignorable_bibliography_paragraph?(node)
                    index += 1
                  elsif annotation_paragraph?(node) &&
                      !Array(bibliography.entries).empty?
                    append_annotations(Array(bibliography.entries).last, node)
                    index += 1
                  else
                    break
                  end
                else
                  break
                end
              end
              index
            end

            def add_entry(bibliography, entry)
              bibliography.entries = Array(bibliography.entries) + [entry]
            end

            # The entry lines of a paragraph: a paragraph carrying several
            # consecutive `* [[[anchor...]]]` lines (adjacent entry lines
            # the AsciiDoc parser leaves as one paragraph when they come
            # from an included file, as the ISO 10303 schema xrefs list
            # does) yields one entry per line.
            def entry_paragraphs(node)
              unless node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                entry = entry_paragraph(node)
                return entry ? [entry] : []
              end

              text = paragraph_text(node)
              chunks = entry_line_chunks(text)
              if chunks.size > 1 && only_entry_lines?(text)
                return chunks.filter_map { |chunk| entry_from_text(chunk) }
              end
              return entry_paragraphs_single(node) if ENTRY_PARAGRAPH.match?(text)

              entries = inline_anchor_entries(node)
              return entries if entries.any?

              embedded_anchor_entry_paragraphs(node)
            end

            # A bibliography entry paragraph whose leading bullet was read
            # as an emphasis delimiter (Ceradoc leaves the `[[[anchor]]]`
            # marker as literal text inside an inline node, e.g. when an
            # entry line carries an unspaced `*` later on): recover the
            # entry from the paragraph text.
            def embedded_anchor_entry_paragraphs(node)
              text = node.content.to_s
              match = /\A\s*(?:[*+-]\s*)?(\[\[\[[^,\]\n]+(?:,[^\]\n]*)?\]\]\])/m
                .match(text) or return []
              rest = text[match.end(0)..].to_s.sub(/\A[\s,;]+/, "").strip
              inner = match[1].sub(/\A\[\[\[/, "").sub(/\]\]\]\z/, "")
              anchor_name, display = inner.split(",", 2)
              entry = ::Ceradoc::CoreModel::BibliographyEntry.new(
                anchor_name: anchor_name.to_s.strip,
                document_id: nilify(display),
              )
              entry.ref_text = ref_text(rest) unless ref_text(rest).empty?
              [entry]
            end

            def entry_paragraphs_single(node)
              entry = entry_paragraph(node)
              entry ? [entry] : []
            end

            # A paragraph whose `[[[anchor,display]]]` marker Ceradoc
            # parsed as an inline anchor node followed by further adjacent
            # entry lines: the following entry lines become entries of
            # their own, and the anchor's entry keeps only its own text.
            def inline_anchor_entries(node)
              entry, rest = inline_anchor_parts(node)
              return [] unless entry

              tail = entry_line_chunks(rest)
              return [entry] if tail.empty? || !only_entry_lines?(rest)

              entry.ref_text = nil
              entry.children = []
              [entry] + tail.filter_map { |chunk| entry_from_text(chunk) }
            end

            def only_entry_lines?(text)
              starts = entry_marker_positions(text)
              return false if starts.empty?

              text[0...starts.first].to_s.strip.empty?
            end

            def entry_line_chunks(text)
              starts = entry_marker_positions(text)
              starts.each_with_index.map do |start, index|
                finish = starts[index + 1] || text.length
                text[start...finish]
              end
            end

            # Every entry marker position: a list marker followed by the
            # triple-bracket bibliography anchor, at the start or after
            # whitespace or the closing bracket of the preceding entry.
            def entry_marker_positions(text)
              positions = []
              offset = 0
              while (match = ENTRY_MARKER.match(text, offset))
                index = match.begin(0)
                previous = index.zero? ? nil : text[index - 1]
                if index.zero? || previous.match?(/\s/) || previous == "]"
                  positions << index
                end
                offset = match.end(0)
              end
              positions
            end

            def entry_from_text(text)
              match = ENTRY_PARAGRAPH.match(text) or return
              entry = ::Ceradoc::CoreModel::BibliographyEntry.new(
                anchor_name: match[1].to_s.strip,
                document_id: nilify(match[2]),
              )
              annotations, rest = split_annotations(match[3].to_s)
              ref_text = ref_text(rest)
              entry.ref_text = ref_text unless ref_text.empty?
              attach_annotations(entry, annotations) unless annotations.empty?
              entry
            end

            def entry_paragraph(node)
              text = paragraph_text(node)
              match = ENTRY_PARAGRAPH.match(text)
              unless match
                entry, = inline_anchor_parts(node)
                return entry
              end

              entry = ::Ceradoc::CoreModel::BibliographyEntry.new(
                anchor_name: match[1].to_s.strip,
                document_id: nilify(match[2]),
              )
              children = entry_children(node)
              if children.empty?
                annotations, rest = split_annotations(match[3].to_s)
                ref_text = ref_text(rest)
                entry.ref_text = ref_text unless ref_text.empty?
                attach_annotations(entry, annotations) unless annotations.empty?
              else
                entry.children = children
                ref_text = ref_text(match[3].to_s)
                entry.ref_text = ref_text unless ref_text.empty?
              end
              entry
            end

            # An entry whose `[[[anchor,display]]]` marker Ceradoc parsed as
            # an inline anchor node: the leading text ends with the list
            # marker `* [`, the anchor node carries `anchor,display`, and
            # the following text starts with the closing bracket. Returns
            # the entry and the paragraph text after the closing bracket.
            def inline_anchor_parts(node)
              return unless node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

              children = Array(node.children)
              return unless children.size >= 3

              first, anchor, following = children[0], children[1], children[2]
              return unless first.is_a?(::Ceradoc::CoreModel::TextContent) &&
                anchor.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                anchor.format_type.to_s == "anchor" &&
                following.is_a?(::Ceradoc::CoreModel::TextContent)
              return unless first.text.to_s.strip.match?(/\A[*+-]\s*\[\z/)
              following_text = following.text.to_s
              return unless following_text.start_with?("]")

              anchor_name, display = anchor.target.to_s.split(",", 2)
              return if anchor_name.to_s.strip.empty?

              entry = ::Ceradoc::CoreModel::BibliographyEntry.new(
                anchor_name: anchor_name.strip,
                document_id: nilify(display),
              )
              rest = following_text.sub(/\A\]/, "")
              ref_text = ref_text(rest)
              entry.ref_text = ref_text unless ref_text.empty?
              remainder = []
              stripped = rest.sub(/\A[\s,;]+/, "")
              unless stripped.empty?
                remainder << ::Ceradoc::CoreModel::TextContent.new(
                  text: stripped,
                )
              end
              remainder.concat(Array(children[3..]))
              entry.children = remainder unless remainder.empty?
              [entry, rest]
            end

            def paragraph_text(node)
              if node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                node.content.to_s
              else
                node.to_s
              end
            end

            # The paragraph's inline children with the entry marker removed
            # from the leading text run: the span annotations the AsciiDoc
            # parser already built as SpanElement nodes stay typed instead
            # of being flattened into the entry text.
            def entry_children(node)
              return [] unless node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

              children = Array(node.children)
              return [] if children.empty?

              strip_entry_marker(children)
            end

            def strip_entry_marker(children)
              result = children.dup
              first = result.first
              return result unless first.is_a?(::Ceradoc::CoreModel::TextContent)

              text = first.text.to_s
              match = /\A\s*[*+-]\s*\[\[\[[^,\]\n]+(?:,[^\]\n]*)?\]\]\]\s*/m.match(text)
              return result unless match

              rest = text[match.end(0)..].to_s.sub(/\A[\s,;]+/, "")
              if rest.empty?
                result.shift
              else
                replacement = ::Ceradoc::CoreModel::TextContent.new(text: rest)
                replacement.source_line = first.source_line
                result[0] = replacement
              end
              result
            end

            def nilify(value)
              text = value.to_s.strip
              text.empty? ? nil : text
            end

            def split_annotations(text)
              annotations = []
              rest = +""
              pos = 0
              text.to_s.scan(ANNOTATION_MACRO) do
                match = Regexp.last_match
                rest << text[pos...match.begin(0)]
                annotations << match[0]
                pos = match.end(0)
              end
              rest << text[pos..].to_s
              [annotations, rest]
            end

            def annotations_only?(text)
              annotations, rest = split_annotations(text)
              !annotations.empty? && ref_text(rest).empty?
            end

            # A paragraph carrying only span annotations (the AsciiDoc
            # parser builds them as SpanElement nodes or leaves the macro
            # text for the Spans pass).
            def annotation_paragraph?(node)
              return false unless node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

              children = Array(node.children)
              spans = children.select do |child|
                child.is_a?(::Ceradoc::CoreModel::SpanElement) &&
                  span_annotation_class(child)
              end
              if spans.any?
                others = children.reject do |child|
                  child.is_a?(::Ceradoc::CoreModel::SpanElement) ||
                    (child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                     child.text.to_s.strip.empty?)
                end
                return others.empty?
              end
              annotations_only?(node.content.to_s)
            end

            def span_annotation_class(node)
              Array(node.element_attributes).find do |attribute|
                %w[class positional].include?(attribute.name.to_s)
              end&.value.to_s
            end

            def ref_text(rest)
              rest.to_s.sub(/\A[\s,;]+/, "").strip
            end

            def append_annotations(entry, node)
              children = if node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                           Array(node.children)
                         else
                           text = node.to_s
                           annotations, rest = split_annotations(text)
                           if annotations.any? && ref_text(rest).empty?
                             [::Ceradoc::CoreModel::TextContent.new(
                               text: text,
                             )]
                           else
                             []
                           end
                         end
              return if children.empty?

              existing = Array(entry.children)
              separator = ::Ceradoc::CoreModel::TextContent.new(text: "\n")
              entry.children = existing + [separator] + children
              if existing.empty?
                annotations = paragraph_annotations(node)
                attach_annotations(entry, annotations) unless annotations.empty?
              end
            end

            # The annotation macros of an annotation paragraph: from the
            # source text when the CoreModel left them literal, or rebuilt
            # from the typed SpanElements when the parser resolved the
            # `span:class[value]` macros into spans itself.
            def paragraph_annotations(node)
              annotations, = split_annotations(paragraph_text(node))
              return annotations unless annotations.empty?

              children = node.is_a?(::Ceradoc::CoreModel::ParagraphBlock) ?
                Array(node.children) : []
              children.filter_map do |child|
                next unless child.is_a?(::Ceradoc::CoreModel::SpanElement)

                klass = span_annotation_class(child)
                klass.empty? ? nil : "span:#{klass}[#{child.content}]"
              end
            end

            def attach_annotations(entry, annotations)
              existing = entry.attr("annotations").to_s
              joined = ([existing, *annotations].reject(&:empty?)).join("\n")
              entry.set_attr("annotations", joined)
            end

            def comment?(node)
              node.is_a?(::Ceradoc::CoreModel::CommentBlock) ||
                node.is_a?(::Ceradoc::CoreModel::CommentLine)
            end

            # A Bibliography nested in a section belongs to the document
            # bibliography: move it to the start of the document body, in
            # document order, where the builders read the document
            # bibliography from (a bibliography node after a section is
            # otherwise absorbed into that section).
            def hoist(core)
              return unless core.is_a?(::Ceradoc::CoreModel::DocumentElement)

              bibliographies = []
              remaining = []
              children = Array(core.children)
              index = 0
              while index < children.length
                child = children[index]
                if child.is_a?(::Ceradoc::CoreModel::Bibliography)
                  bibliographies << child
                  index = absorb_bibliography_tails(child, children, index + 1)
                  next
                end
                extract_bibliographies(child, bibliographies)
                remaining << child
                index += 1
              end
              core.children = bibliographies + remaining
            end

            def extract_bibliographies(node, out)
              return unless node.is_a?(::Ceradoc::CoreModel::SectionElement)

              remaining = []
              children = Array(node.children)
              index = 0
              while index < children.length
                child = children[index]
                if child.is_a?(::Ceradoc::CoreModel::Bibliography)
                  out << child
                  index = absorb_bibliography_tails(child, children,
                                                    index + 1)
                  next
                end
                extract_bibliographies(child, out)
                remaining << child
                index += 1
              end
              node.children = remaining
            end

            def absorb_bibliography_tails(bibliography, children, index)
              while index < children.length &&
                  bibliography_tail_block?(children[index])
                tail = children[index]
                tail.set_attr("bibliography-tail", "true")
                bibliography.children =
                  Array(bibliography.children) + [tail]
                index += 1
              end
              index
            end

            def bibliography_tail_block?(node)
              node.is_a?(::Ceradoc::CoreModel::SourceBlock) ||
                node.is_a?(::Ceradoc::CoreModel::ListingBlock) ||
                node.is_a?(::Ceradoc::CoreModel::AnnotationBlock) ||
                node.is_a?(::Ceradoc::CoreModel::ExampleBlock) ||
                node.is_a?(::Ceradoc::CoreModel::ParagraphBlock) ||
                node.is_a?(::Ceradoc::CoreModel::Table)
            end
          end
        end
      end
    end
  end
end
