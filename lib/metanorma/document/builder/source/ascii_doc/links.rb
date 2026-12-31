# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # The AsciiDoc parse model tells a bare URL autolink (the legacy
          # front end renders it as an empty link, or as plain text when
          # the URL is not preceded by an AsciiDoc link boundary) from an
          # explicit link macro carrying display text.
          class Links
            BOUNDARY = /\A(?:\p{Blank}|[<>()\[\];"'])\z/.freeze
            SKIP_ATTRIBUTES = %i[
              element_order metadata_entries element_attributes edges
            ].freeze
            private_constant :BOUNDARY, :SKIP_ATTRIBUTES

            def self.apply(parsed, core)
              new.apply(parsed, core)
              core
            end

            def apply(parsed, core)
              mark_autolinks(parsed, core) if parsed
              unwrap_unbound_autolinks(core)
            end

            private

            def mark_autolinks(parsed, core)
              source = collect(parsed,
                               ::Ceradoc::AsciiDoc::Model::Inline::Link)
              target = collect(core, ::Ceradoc::CoreModel::LinkElement)
              return if source.empty? || target.empty?

              if source.size == target.size
                source.zip(target).each { |original, node| mark_autolink(node, original) }
              else
                queues = Hash.new { |hash, key| hash[key] = [] }
                source.each { |original| queues[original.path.to_s] << original }
                target.each do |node|
                  original = queues[node.target.to_s].shift
                  mark_autolink(node, original) if original
                end
              end
            end

            def mark_autolink(node, original)
              node.set_attr("link-autolink",
                            original.name.nil? ? "true" : "false")
            end

            def unwrap_unbound_autolinks(core)
              each_children(core) do |parent, attribute, children|
                updated = []
                changed = false
                children.each_with_index do |child, index|
                  if autolink?(child) &&
                      !boundary_before?(children, index)
                    updated << ::Ceradoc::CoreModel::TextContent.new(
                      text: child.target.to_s,
                    )
                    changed = true
                  else
                    updated << child
                  end
                end
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def autolink?(node)
              node.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                node.attr("link-autolink").to_s == "true"
            end

            def boundary_before?(children, index)
              char = previous_text_char(children, index)
              char.nil? || BOUNDARY.match?(char)
            end

            def previous_text_char(children, index)
              (index - 1).downto(0) do |i|
                text = inline_text(children[i])
                return text[-1] unless text.empty?
              end
              nil
            end

            def inline_text(node)
              case node
              when ::Ceradoc::CoreModel::TextContent
                node.text.to_s
              when ::Ceradoc::CoreModel::InlineElement,
                   ::Ceradoc::CoreModel::LinkElement
                children = Array(node.children)
                text = if children.empty?
                         node.content.to_s
                       else
                         children.map { |child| inline_text(child) }.join
                       end
                text
              else
                ""
              end
            end

            def each_children(node, seen = {}.compare_by_identity, &blk)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| each_children(child, seen, &blk) }
                return
              end
              return unless node.is_a?(::Lutaml::Model::Serializable)

              node.class.attributes.each_key do |name|
                next if SKIP_ATTRIBUTES.include?(name)

                value = node.public_send(name)
                if value.is_a?(Array)
                  yield(node, name, value)
                  value.each { |child| each_children(child, seen, &blk) }
                elsif value.is_a?(::Lutaml::Model::Serializable)
                  each_children(value, seen, &blk)
                end
              end
            end

            def collect(node, klass, seen = {}.compare_by_identity, out = [])
              return out if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| collect(child, klass, seen, out) }
                return out
              end
              return out unless node.is_a?(::Lutaml::Model::Serializable)

              out << node if node.is_a?(klass)
              node.class.attributes.each_key do |name|
                next if SKIP_ATTRIBUTES.include?(name)

                value = node.public_send(name)
                collect(value, klass, seen, out) if
                  value.is_a?(Array) ||
                    value.is_a?(::Lutaml::Model::Serializable)
              end
              out
            end
          end
        end
      end
    end
  end
end
