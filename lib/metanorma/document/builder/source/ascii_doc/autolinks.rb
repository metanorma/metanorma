# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # A bare URL autolink: the AsciiDoc CoreModel keeps trailing
          # sentence punctuation (a full stop ending the sentence, ...) in
          # the link target; the legacy front end excludes it from the URL
          # and leaves it as the text after the link.
          class Autolinks
            TRAILING = /[.,?!)\]]+\z/.freeze
            private_constant :TRAILING

            def self.apply(core)
              new.apply(core)
              core
            end

            def apply(core)
              walk(core)
            end

            private

            def walk(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| walk(child, seen) }
              elsif node.is_a?(Lutaml::Model::Serializable)
                WalkableAttributes.names(node.class).each do |name|
                  value = node.public_send(name)
                  if inline_children?(value)
                    expanded = expand_array(value)
                    if expanded
                      node.public_send(:"#{name}=", expanded)
                      value = node.public_send(name)
                    end
                    walk(value, seen)
                  elsif value.is_a?(Array) ||
                      value.is_a?(Lutaml::Model::Serializable)
                    walk(value, seen)
                  end
                end
              end
            end

            def inline_children?(value)
              value.is_a?(Array) && value.any? do |child|
                child.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                  autolink?(child) && split_trailing(child.target)
              end
            end

            def autolink?(node)
              node.content.to_s == node.target.to_s
            end

            def split_trailing(target)
              text = target.to_s
              match = TRAILING.match(text) or return
              base = text.sub(TRAILING, "")
              return if base.empty?

              [base, match[0]]
            end

            def expand_array(children)
              result = []
              children.each do |child|
                parts = split_link(child)
                if parts
                  result.concat(parts)
                else
                  result << child
                end
              end
              result
            end

            def split_link(node)
              return unless node.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                autolink?(node)

              base, suffix = split_trailing(node.target)
              return unless base

              node.target = base
              node.content = base
              text = ::Ceradoc::CoreModel::TextContent.new(text: suffix)
              text.source_line = node.source_line
              [node, text]
            end
          end
        end
      end
    end
  end
end
