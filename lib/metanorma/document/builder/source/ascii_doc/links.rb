# frozen_string_literal: true

require "uri"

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
            # `*` is a constrained emphasis delimiter, not part of the
            # autolink target (the parser splits it off), so the
            # reattachment stops before it.
            URL_TAIL = /\A[^\s\[\]<>"`*]+/.freeze
            URL_PUNCTUATION = /[.,;:!?)\]]+\z/.freeze
            SKIP_ATTRIBUTES = %i[
              element_order metadata_entries element_attributes edges
            ].freeze
            private_constant :BOUNDARY, :URL_TAIL, :URL_PUNCTUATION,
                             :SKIP_ATTRIBUTES

            def self.apply(parsed, core)
              new.apply(parsed, core)
              core
            end

            def self.repair_split_links(core)
              new.repair_split_links(core)
              core
            end

            # A bare `link:target` without the macro's square brackets is
            # plain text in AsciiDoc, but the parser reads it as an empty
            # link; restore the literal text when the source carries no
            # `link:target[]` macro for it.
            def self.restore_bracketless_link_macros(core, texts)
              new.restore_bracketless_link_macros(core, texts)
              core
            end

            def apply(parsed, core)
              split_bracketed_link_labels(core)
              strip_scheme_links(core)
              repair_split_links(core)
              mark_autolinks(parsed, core) if parsed
              unwrap_unbound_autolinks(core)
              split_mailto_macros(core)
              split_bare_emails(core)
            end

            def repair_split_links(core)
              each_children(core) do |parent, attribute, children|
                updated = []
                changed = false
                index = 0
                while index < children.length
                  child = children[index]
                  following = children[index + 1]
                  if child.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                      child.target.to_s.match?(%r{\A(?:https?|file|ftp|irc)://}) &&
                      following.is_a?(::Ceradoc::CoreModel::TextContent)
                    text = following.text.to_s
                    match = /\A[^\s_]*[^\x00-\x7F][^\s_]*/.match(text)
                    if match
                      old_target = child.target.to_s
                      prefix = match[0]
                      child.target = "#{old_target}#{prefix}"
                      if child.content.to_s == old_target
                        child.content = child.target
                      end
                      rest = text[prefix.length..].to_s
                      updated << child
                      unless rest.empty?
                        updated << ::Ceradoc::CoreModel::TextContent.new(
                          text: rest, source_line: following.source_line,
                        )
                      end
                      changed = true
                      index += 2
                      next
                    elsif child.content.to_s == child.target.to_s &&
                        (extended = extend_autolink_target(child.target, text))
                      old_target = child.target.to_s
                      target, added = extended
                      child.target = target
                      child.content = target if child.content.to_s == old_target
                      rest = text[added.length..].to_s
                      updated << child
                      unless rest.empty?
                        updated << ::Ceradoc::CoreModel::TextContent.new(
                          text: rest, source_line: following.source_line,
                        )
                      end
                      changed = true
                      index += 2
                      next
                    end
                  end
                  updated << child
                  index += 1
                end
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            URL_SCHEME = /\A[a-z][a-z0-9+.-]*:/i.freeze
            private_constant :URL_SCHEME

            def restore_bracketless_link_macros(core, texts)
              source = Array(texts).join("\n")
              return if source.empty?

              remaining = Hash.new(0)
              collect(core, ::Ceradoc::CoreModel::LinkElement).each do |node|
                target = node.target.to_s
                next if target.empty? || target.match?(URL_SCHEME)
                next unless empty_link_display?(node)

                remaining[target] += source.scan("link:#{target}[]").size
              end
              return if remaining.empty?

              each_children(core) do |parent, attribute, children|
                updated = []
                changed = false
                children.each do |child|
                  if child.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                      empty_link_display?(child)
                    target = child.target.to_s
                    if !target.empty? && !target.match?(URL_SCHEME)
                      if remaining[target].positive?
                        remaining[target] -= 1
                      else
                        updated << ::Ceradoc::CoreModel::TextContent.new(
                          text: "link:#{target}",
                          source_line: child.source_line,
                        )
                        changed = true
                        next
                      end
                    end
                  end
                  updated << child
                end
                parent.public_send("#{attribute}=", updated) if changed
              end
            end

            def empty_link_display?(node)
              return false unless Array(node.children).empty?

              visible = node.content.to_s
              visible.empty? || visible == node.target.to_s
            end

            # A bare URL whose label the AsciiDoc front end left inside the
            # target (`https://...pdf[label]`, a URL carrying parentheses):
            # split the bracketed label off the target.
            BRACKETED_URL_LABEL =
              /\A((?:https?|file|ftp|irc):\/\/[^\s\[\]]+)\[([^\[\]]*)\]([.,;:!?)]*)\z/i
            private_constant :BRACKETED_URL_LABEL

            def split_bracketed_link_labels(core)
              split_bracketed_links_in(core)
            end

            def split_bracketed_links_in(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.replace(node.flat_map do |child|
                  split_bracketed_child(child, seen)
                end)
                return
              end
              return unless node.is_a?(::Lutaml::Model::Serializable)

              if node.is_a?(::Ceradoc::CoreModel::LinkElement)
                split_bracketed_link(node)
                return
              end
              node.class.attributes.each_key do |name|
                next if SKIP_ATTRIBUTES.include?(name)

                value = node.public_send(name)
                split_bracketed_links_in(value, seen) if
                  value.is_a?(Array) ||
                    value.is_a?(::Lutaml::Model::Serializable)
              end
            end

            def split_bracketed_child(child, seen)
              return [child] if child.nil? || seen[child]

              seen[child] = true
              if child.is_a?(::Ceradoc::CoreModel::LinkElement)
                return split_bracketed_link(child)
              end
              if child.is_a?(::Lutaml::Model::Serializable)
                child.class.attributes.each_key do |name|
                  next if SKIP_ATTRIBUTES.include?(name)

                  value = child.public_send(name)
                  split_bracketed_links_in(value, seen) if
                    value.is_a?(Array) ||
                      value.is_a?(::Lutaml::Model::Serializable)
                end
              end
              [child]
            end

            def split_bracketed_link(link)
              target = link.target.to_s
              content = link.content.to_s
              match = BRACKETED_URL_LABEL.match(target)
              return [link] unless match
              return [link] unless content.empty? || content == target

              label = match[2]
              link.target = match[1]
              link.content = label
              children = Array(link.children)
              if children.size == 1 &&
                  children.first.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  children.first.text.to_s == target
                children.first.text = label
                link.children = children
              end
              return [link] if match[3].to_s.empty?

              [link, ::Ceradoc::CoreModel::TextContent.new(
                text: match[3], source_line: link.source_line,
              )]
            end

            def strip_scheme_links(core)
              each_children(core) do |parent, attribute, children|
                updated = []
                changed = false
                children.each do |child|
                  if child.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                      child.target.to_s.match?(/\A(?:https?|ftp|file|irc):\z/i)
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

            private

            # A bare URL the AsciiDoc parser ended at a character that a
            # URL carries (the legacy autolink keeps it inside the target):
            # extend the target with the leading run of the following text
            # node, leaving trailing sentence punctuation as text.
            def extend_autolink_target(target, text)
              head = URL_TAIL.match(text.to_s) or return nil
              added = head[0].sub(URL_PUNCTUATION, "")
              added.empty? ? nil : ["#{target}#{added}", added]
            end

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

            EMAIL_CHARS = (
              "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" \
              "0123456789.!#$%&'*+/=?^_`{|}~@-"
            ).freeze
            EMAIL_CHAR_BYTES = EMAIL_CHARS.bytes.each_with_object(
              Array.new(256, false),
            ) { |byte, table| table[byte] = true }.freeze
            VERBATIM_BLOCKS = [
              ::Ceradoc::CoreModel::SourceBlock,
              ::Ceradoc::CoreModel::ListingBlock,
              ::Ceradoc::CoreModel::LiteralBlock,
              ::Ceradoc::CoreModel::PassBlock,
              ::Ceradoc::CoreModel::StemBlock,
              ::Ceradoc::CoreModel::CommentBlock,
            ].freeze
            VERBATIM_INLINE = %w[monospace stem].freeze
            private_constant :EMAIL_CHARS, :EMAIL_CHAR_BYTES, :VERBATIM_BLOCKS,
                             :VERBATIM_INLINE

            # The legacy inline anchor conversion turns a bare e-mail
            # address into a link whose visible contents are empty (the
            # Asciidoctor e-mail node's text is the address, which the
            # converter suppresses when it repeats the mailto target).
            def split_bare_emails(core)
              split_emails_in(core)
            end

            MAILTO_MACRO = /mailto:([^\s\[\]<>()]+)\[\]/.freeze
            private_constant :MAILTO_MACRO

            # A `mailto:address[]` link macro the CoreModel keeps as literal
            # text: its link has an empty display (the converter suppresses
            # a display that repeats the mailto target).
            def split_mailto_macros(core)
              split_mailto_in(core)
            end

            def split_mailto_in(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| split_mailto_in(child, seen) }
                return
              end
              return unless node.is_a?(::Lutaml::Model::Serializable)
              return if verbatim_mailto_parent?(node)

              node.class.attributes.each_key do |name|
                next if SKIP_ATTRIBUTES.include?(name)

                value = node.public_send(name)
                if value.is_a?(Array)
                  updated, changed = mailto_children(value)
                  node.public_send("#{name}=", updated) if changed
                  split_mailto_in(updated, seen)
                elsif value.is_a?(::Lutaml::Model::Serializable)
                  split_mailto_in(value, seen)
                end
              end
              return unless node.is_a?(::Ceradoc::CoreModel::DefinitionItem)

              %i[definition_children term_children].each do |accessor|
                children = Array(node.public_send(accessor))
                updated, changed = mailto_children(children)
                node.public_send(:"#{accessor}=", updated) if changed
                split_mailto_in(updated, seen)
              end
            end

            def mailto_children(children)
              updated = []
              changed = false
              children.each do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  pieces = mailto_pieces(child.text.to_s)
                  if pieces
                    updated.concat(pieces)
                    changed = true
                    next
                  end
                end
                updated << child
              end
              [updated, changed]
            end

            def mailto_pieces(text)
              return nil unless text.include?("mailto:")

              pieces = []
              position = 0
              while (match = MAILTO_MACRO.match(text, position))
                before = text[position...match.begin(0)].to_s
                unless before.empty?
                  pieces << ::Ceradoc::CoreModel::TextContent.new(text: before)
                end
                pieces << ::Ceradoc::CoreModel::LinkElement.new(
                  target: "mailto:#{match[1]}",
                )
                position = match.end(0)
              end
              return nil if pieces.empty?

              tail = text[position..].to_s
              pieces << ::Ceradoc::CoreModel::TextContent.new(text: tail) unless
                tail.empty?
              pieces
            end

            def split_emails_in(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| split_emails_in(child, seen) }
                return
              end
              return unless node.is_a?(::Lutaml::Model::Serializable)
              return if verbatim_email_parent?(node)

              WalkableAttributes.names(node.class).each do |name|
                next if SKIP_ATTRIBUTES.include?(name)

                value = node.public_send(name)
                if value.is_a?(Array)
                  updated, changed = split_email_children(value)
                  node.public_send("#{name}=", updated) if changed
                  split_emails_in(updated, seen)
                elsif value.is_a?(::Lutaml::Model::Serializable)
                  split_emails_in(value, seen)
                end
              end
            end

            def verbatim_email_parent?(node)
              return true if VERBATIM_BLOCKS.any? { |klass| node.is_a?(klass) }
              return true if node.is_a?(::Ceradoc::CoreModel::TableCell)
              return true if node.is_a?(::Ceradoc::CoreModel::LinkElement)
              node.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                VERBATIM_INLINE.include?(node.resolve_format_type)
            end

            # A table cell's bare e-mail addresses are not auto-linked, but
            # an authored `mailto:` macro inside the cell still becomes a
            # link.
            def verbatim_mailto_parent?(node)
              return true if VERBATIM_BLOCKS.any? { |klass| node.is_a?(klass) }
              return true if node.is_a?(::Ceradoc::CoreModel::LinkElement)
              node.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                VERBATIM_INLINE.include?(node.resolve_format_type)
            end

            def split_email_children(children)
              updated = []
              changed = false
              children.each do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  pieces = email_pieces(child.text.to_s)
                  if pieces
                    updated.concat(pieces)
                    changed = true
                    next
                  end
                end
                updated << child
              end
              [updated, changed]
            end

            # Byte scan: the e-mail character set is ASCII and UTF-8
            # continuation bytes are never ASCII, so scanning bytes is exact
            # and avoids the quadratic character index of a multibyte run.
            def email_pieces(text)
              bytes = text.b
              size = bytes.bytesize
              pieces = []
              found = false
              buffer_start = 0
              index = 0
              while index < size
                unless EMAIL_CHAR_BYTES[bytes.getbyte(index)]
                  index += 1
                  next
                end
                start = index
                index += 1 while index < size &&
                  EMAIL_CHAR_BYTES[bytes.getbyte(index)]
                run = text.byteslice(start, index - start)
                email = valid_email_prefix(run)
                unless email
                  next
                end
                found = true
                if start > buffer_start
                  pieces << ::Ceradoc::CoreModel::TextContent.new(
                    text: text.byteslice(buffer_start, start - buffer_start),
                  )
                end
                pieces << ::Ceradoc::CoreModel::LinkElement.new(
                  target: "mailto:#{email}",
                )
                buffer_start = start + email.bytesize
              end
              return nil unless found

              if buffer_start < size
                pieces << ::Ceradoc::CoreModel::TextContent.new(
                  text: text.byteslice(buffer_start, size - buffer_start),
                )
              end
              pieces
            end

            def valid_email_prefix(run)
              return nil unless run.include?("@")

              candidate = run.dup
              while !candidate.empty?
                if URI::MailTo::EMAIL_REGEXP.match?(candidate) &&
                    candidate.split("@", 2).last.include?(".")
                  return candidate
                end
                return nil unless %w[- .].include?(candidate[-1])

                candidate = candidate[0...-1]
              end
              nil
            end

            def each_children(node, seen = {}.compare_by_identity, &blk)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| each_children(child, seen, &blk) }
                return
              end
              return unless node.is_a?(::Lutaml::Model::Serializable)

              WalkableAttributes.names(node.class).each do |name|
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
              WalkableAttributes.names(node.class).each do |name|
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
