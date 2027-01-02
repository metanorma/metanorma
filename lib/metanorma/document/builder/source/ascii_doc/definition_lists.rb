# frozen_string_literal: true

require "ceradoc/asciidoc/serializer"
require "ceradoc/asciidoc/serializer/serializers/base"

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Index terms and language variants inside a definition item's
          # definition: the CoreModel drops them from `definition_children`
          # (the visible term loses its text too), while the paired AsciiDoc
          # parse model keeps them as Inline::Macro nodes. Rebuild an
          # affected item's definition children from the parse model's
          # serialized definition, spelling the paren index macros back in
          # the syntax the CoreModel paragraph parser converts to typed
          # index elements.
          class DefinitionLists
            INDEX_MARKERS = {
              "index-visible" => ["((", "))"],
              "index-concealed" => ["(((", ")))"],
            }.freeze
            INDEX_MACRO = /(index-(?:visible|concealed)):\[/.freeze
            # Inline macros the CoreModel definition parser drops along with
            # their content.
            DROPPED_MACROS = %w[lang].freeze
            private_constant :INDEX_MARKERS, :INDEX_MACRO, :DROPPED_MACROS

            def self.apply(parsed, core)
              ensure_macro_serializer
              new.apply(parsed, core)
              core
            end

            # The Ceradoc AsciiDoc serializers register no serializer for
            # the generic inline macro in the installed version; the
            # definition rebuild serializes macro content (`index:see[...]`,
            # `footnote:...` text), so install the plain notation when the
            # registry holds none. The registry keeps its entries per
            # Ractor, so no shared class state is written: a compile in a
            # worker Ractor installs the serializer in that Ractor's own
            # registry state.
            def self.ensure_macro_serializer
              registry = ::Ceradoc::AsciiDoc::Serializer::ElementRegistry
              model = ::Ceradoc::AsciiDoc::Model::Inline::Macro
              return if registry.registered?(model)

              serializer = Class.new(
                ::Ceradoc::AsciiDoc::Serializer::Serializers::Base,
              ) do
                def to_adoc(model, _options = {})
                  "#{model.name}:#{model.target}[#{model.text}]"
                end
              end
              registry.register(model, serializer)
            rescue LoadError, NameError
              nil
            end

            def apply(parsed, core)
              source = collect_nodes(parsed,
                                     ::Ceradoc::AsciiDoc::Model::List::DefinitionItem)
              target = collect_nodes(core,
                                     ::Ceradoc::CoreModel::DefinitionItem)

              Pairing.pair(source, target).each do |original, item|
                restore(original, item)
              end
            end

            private

            def collect_nodes(node, klass, seen = {}.compare_by_identity,
                              out = [])
              return out if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| collect_nodes(child, klass, seen, out) }
              elsif node.is_a?(Lutaml::Model::Serializable)
                out << node if node.is_a?(klass)
                WalkableAttributes.names(node.class).each do |name|
                  value = node.public_send(name)
                  collect_nodes(value, klass, seen, out) if
                    value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
                end
              end
              out
            end

            def restore(original, item)
              contents = Array(original.contents)
              return if contents.empty?

              breaks = parsed_breaks(contents)
              return unless restorable_macros?(contents) || !breaks.empty?

              source = definition_source(contents, breaks)
              children = definition_children(source)
              item.definition_children = children unless children.empty?
            end

            def restorable_macros?(contents)
              collect_nodes(contents,
                            ::Ceradoc::AsciiDoc::Model::Inline::Macro)
                .any? do |macro|
                  name = macro.name.to_s
                  name.start_with?("index") || DROPPED_MACROS.include?(name)
                end
            end

            def parsed_breaks(contents)
              contents.each_index.select do |index|
                next false if index >= contents.size - 1

                contents[index].source_line.nil?
              end
            end

            def definition_source(contents, breaks)
              parts = []
              contents.each_with_index do |content, index|
                line = restore_index_macros(
                  content.to_adoc.sub(/\n+\z/, ""),
                ).gsub("\n", " ")
                # The serialized line already carries its hard-break
                # marker; the separator below restores it once.
                line = line.sub(/\s*\+\z/, "") if breaks.include?(index)
                parts << line
                next if index >= contents.size - 1

                parts << (breaks.include?(index) ? " +\n" : " ")
              end
              parts.join
            end

            def definition_children(source)
              document = ::Ceradoc::AsciiDoc.parse_to_core("#{source}\n")
              Array(document.children).flat_map do |block|
                if block.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                  Array(block.children)
                else
                  []
                end
              end
            end

            def restore_index_macros(text)
              out = +""
              rest = text.to_s
              until rest.empty?
                match = INDEX_MACRO.match(rest)
                unless match
                  out << rest
                  break
                end
                out << match.pre_match
                rest = match.post_match
                inner, rest = take_bracketed(rest)
                open, close = INDEX_MARKERS.fetch(match[1])
                out << "#{open}#{inner}#{close}"
              end
              out
            end

            # Consume an inline macro's bracket argument, including any
            # nested bracket pairs in its text, and return the text and the
            # remainder after the closing bracket. Byte scan (the tokens are
            # ASCII; a character loop over a UTF-8 run rescans per index).
            def take_bracketed(text)
              bytes = text.b
              depth = 1
              index = 0
              while index < bytes.bytesize
                byte = bytes.getbyte(index)
                if byte == 0x5c # "\\"
                  index += 2
                  next
                end
                depth += 1 if byte == 0x5b # "["
                if byte == 0x5d # "]"
                  depth -= 1
                  if depth.zero?
                    return [
                      text.byteslice(0, index),
                      text.byteslice(index + 1, bytes.bytesize - index - 1)
                        .to_s,
                    ]
                  end
                end
                index += 1
              end
              [text, ""]
            end
          end
        end
      end
    end
  end
end
