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

            # A `span:key[value]` annotation macro.
            ANNOTATION_MACRO = /span:([^\s\[]+)\[([^\]]*)\]/
            private_constant :ANNOTATION_MACRO

            def self.apply(core)
              new.apply(core)
              core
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
                node.class.attributes.each_key do |name|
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

            # A section whose content is only bibliography entry paragraphs
            # (and the annotation paragraphs that follow them) is the
            # bibliography section the CoreModel failed to classify.
            def section_bibliography(section)
              entries = []
              Array(section.children).each do |child|
                next if comment?(child)
                return unless child.is_a?(::Ceradoc::CoreModel::ParagraphBlock)

                text = child.content.to_s
                if (entry = entry_paragraph(text))
                  entries << entry
                elsif annotations_only?(text) && !entries.empty?
                  append_annotations(entries.last, text)
                else
                  return
                end
              end
              return if entries.empty?

              ::Ceradoc::CoreModel::Bibliography.new(
                id: section.id, title: section.title, level: section.level,
                entries: entries,
              )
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
              while index < children.length &&
                  children[index].is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                text = children[index].content.to_s
                if (entry = entry_paragraph(text))
                  add_entry(bibliography, entry)
                  index += 1
                elsif annotations_only?(text) &&
                    !Array(bibliography.entries).empty?
                  append_annotations(Array(bibliography.entries).last, text)
                  index += 1
                else
                  break
                end
              end
              index
            end

            def add_entry(bibliography, entry)
              bibliography.entries = Array(bibliography.entries) + [entry]
            end

            def entry_paragraph(text)
              match = ENTRY_PARAGRAPH.match(text.to_s) or return
              annotations, rest = split_annotations(match[3].to_s)
              entry = ::Ceradoc::CoreModel::BibliographyEntry.new(
                anchor_name: match[1].to_s.strip,
                document_id: nilify(match[2]),
              )
              ref_text = ref_text(rest)
              entry.ref_text = ref_text unless ref_text.empty?
              attach_annotations(entry, annotations) unless annotations.empty?
              entry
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

            def ref_text(rest)
              rest.to_s.sub(/\A[\s,;]+/, "").strip
            end

            def append_annotations(entry, text)
              annotations, = split_annotations(text)
              attach_annotations(entry, annotations)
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
              remaining = Array(core.children).filter_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::Bibliography)
                  bibliographies << child
                  nil
                else
                  extract_bibliographies(child, bibliographies)
                  child
                end
              end
              core.children = bibliographies + remaining
            end

            def extract_bibliographies(node, out)
              return unless node.is_a?(::Ceradoc::CoreModel::SectionElement)

              node.children = Array(node.children).filter_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::Bibliography)
                  out << child
                  nil
                else
                  extract_bibliographies(child, out)
                  child
                end
              end
            end
          end
        end
      end
    end
  end
end
