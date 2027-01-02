# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Bare URLs in a text run: the legacy front end's link-protection
          # preprocessor rewrites them into links before parsing, including
          # in bibliography reference text and structured annotation lines
          # the AsciiDoc CoreModel keeps as literal text.
          class BareLinks
            URL = %r{(?<![\p{Alnum}\\"])((?:https?|file|ftp|irc)://[^\s\[\]<>"`]+)}
            TRAILING = /[.,;:!?)\]]+\z/
            private_constant :URL, :TRAILING

            SKIP_NODES = [
              ::Ceradoc::CoreModel::TableCell,
              ::Ceradoc::CoreModel::LinkElement,
              ::Ceradoc::CoreModel::MonospaceElement,
              ::Ceradoc::CoreModel::StemElement,
              ::Ceradoc::CoreModel::RawInlineElement,
              ::Ceradoc::CoreModel::TermElement,
              ::Ceradoc::CoreModel::SourceBlock,
              ::Ceradoc::CoreModel::ListingBlock,
              ::Ceradoc::CoreModel::LiteralBlock,
            ].freeze
            private_constant :SKIP_NODES

            def self.apply(core, **features)
              new.apply(core, **features)
              core
            end

            def apply(core, features: nil)
              if !features || features[:truncated_url]
                repair_truncated_links(core)
              end
              unwrap_invalid_links(core)
              walk(core, false)
            end

            private

            def unwrap_invalid_links(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.map! do |child|
                  if child.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                      invalid_bare_link?(child)
                    text_node(child.target.to_s, child)
                  else
                    child
                  end
                end
                node.each { |child| unwrap_invalid_links(child, seen) }
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              WalkableAttributes.names(node.class).each do |name|
                value = node.public_send(name)
                unwrap_invalid_links(value, seen) if
                  value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
              end
            end

            def invalid_bare_link?(link)
              target = link.target.to_s
              content = link.content.to_s
              return false unless target.match?(%r{\A(?:https?|file|ftp|irc)://}i)
              return false unless content.empty? || content == target

              !valid_host?(target)
            end

            # A bare URL the parser cut at an exclamation mark
            # (`.../T-REC-G.722-198703-I!AppII/en`): the rest of the URL is
            # the text run right after the link. Reattach it to the link
            # target; the trailing punctuation rule then restores any
            # sentence punctuation to the text.
            def repair_truncated_links(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                repair_link_children(node)
                node.each { |child| repair_truncated_links(child, seen) }
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              WalkableAttributes.names(node.class).each do |name|
                value = node.public_send(name)
                repair_truncated_links(value, seen) if
                  value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
              end
            end

            def repair_link_children(children)
              children.any? do |child|
                child.is_a?(::Ceradoc::CoreModel::LinkElement)
              end or return
              index = 0
              while index < children.length
                link = children[index]
                following = children[index + 1]
                suffix = link.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                  !link.target.to_s.empty? &&
                  link.content.to_s == link.target.to_s &&
                  following.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  bang_suffix(following.text.to_s)
                unless suffix
                  index += 1
                  next
                end

                old_target = link.target.to_s
                link.target = "#{old_target}#{suffix}"
                link.content = link.target if link.content.to_s == old_target
                rest = following.text.to_s[suffix.length..].to_s
                if rest.empty?
                  children.delete_at(index + 1)
                else
                  children[index + 1] =
                    ::Ceradoc::CoreModel::TextContent.new(
                      text: rest, source_line: following.source_line,
                    )
                end
                index += 1
              end
            end

            def bang_suffix(text)
              match = /\A![^\s\[\]<>"`]+/.match(text)
              match && match[0]
            end

            def walk(node, skip, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| walk(child, skip, seen) }
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              skip ||= SKIP_NODES.any? { |klass| node.is_a?(klass) }
              WalkableAttributes.names(node.class).each do |name|
                value = node.public_send(name)
                if !skip && value.is_a?(Array) &&
                    value.any? do |item|
                      item.is_a?(::Ceradoc::CoreModel::TextContent) &&
                        item.text.to_s.include?("://")
                    end
                  updated = split_text_children(value)
                  node.public_send(:"#{name}=", updated) unless updated == value
                  walk(updated, skip, seen)
                elsif value.is_a?(Array) ||
                    value.is_a?(Lutaml::Model::Serializable)
                  walk(value, skip, seen)
                end
              end
              expand_content_node(node, skip)
            end

            def expand_content_node(node, skip)
              return if skip
              return unless node.is_a?(::Ceradoc::CoreModel::Block)
              return unless Array(node.children).empty?

              content = node.content.to_s
              return unless content.include?("://")

              original = ::Ceradoc::CoreModel::TextContent.new(text: content)
              original.source_line = node.source_line if node.source_line
              updated = split_text(original)
              return if updated.size == 1 && updated.first.equal?(original)

              node.children = updated
            end

            def split_text_children(children)
              previous = nil
              children.flat_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  original = child.text.to_s
                  pieces = split_text(child, previous)
                  previous = original[-1] unless original.empty?
                  pieces
                else
                  if child.is_a?(::Ceradoc::CoreModel::HardLineBreakElement)
                    previous = nil
                  else
                    text = sibling_text(child)
                    previous = text[-1] unless text.empty?
                  end
                  [child]
                end
              end
            end

            def sibling_text(node)
              if node.is_a?(::Ceradoc::CoreModel::InlineElement)
                nested = Array(node.children)
                return nested.map { |child| sibling_text(child) }.join unless
                  nested.empty?
                node.content.to_s
              else
                ""
              end
            end

            def split_text(node, previous = nil)
              text = node.text.to_s
              return [node] unless text.include?("://")

              result = []
              position = 0
              search = 0
              while (match = URL.match(text, search))
                if match.begin(0).zero? && blocked_previous?(previous)
                  search = 1
                  next
                end
                url = match[1].sub(TRAILING, "")
                if url.empty? || !valid_host?(url)
                  search = match.begin(0) + 1
                  next
                end
                before = text[position...match.begin(0)]
                result << text_node(before, node) unless before.empty?
                link = ::Ceradoc::CoreModel::LinkElement.new(target: url)
                result << link
                position = match.begin(0) + url.length
                search = position
                break if position <= match.begin(0)
              end
              return [node] if result.empty?

              tail = text[position..].to_s
              result << text_node(tail, node) unless tail.empty?
              result
            end

            # A placeholder authority with a non-numeric port
            # (`http://hostname:port/...`) is not a valid URI and the
            # legacy front end leaves it as text.
            def valid_host?(url)
              authority = url.sub(%r{\A[a-z][a-z0-9+.-]*://}i, "")
                .split(%r{[/?#]}, 2).first.to_s
              hostport = authority.split("@").last.to_s
              return true if hostport.start_with?("[")

              host, port = hostport.split(":", 2)
              return false if host.to_s.empty?

              port.nil? || port.empty? || port.match?(/\A\d+\z/)
            end

            def blocked_previous?(char)
              char && char.match?(/[\p{Alnum}\\"`]/)
            end

            def text_node(text, original)
              node = ::Ceradoc::CoreModel::TextContent.new(text: text)
              node.source_line = original.source_line if original.source_line
              node
            end
          end
        end
      end
    end
  end
end
