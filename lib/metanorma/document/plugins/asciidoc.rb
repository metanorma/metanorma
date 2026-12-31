# frozen_string_literal: true

# Native Ceradoc autoloads its own frontend. Only the Ruby distribution
# needs the separate ceradoc-adoc gem, which exports the same require path.
require "ceradoc/asciidoc" unless defined?(Ceradoc::AsciiDoc)

module Metanorma
  module Document
    class Plugins
      # Ceradoc's transformer is a singleton. Scope the registry to this
      # parse so concurrent builds can recognize different block styles.
      module AsciiDoc
        def self.with_plugins(plugins)
          previous = Thread.current[:metanorma_block_plugins]
          Thread.current[:metanorma_block_plugins] = plugins
          yield
        ensure
          Thread.current[:metanorma_block_plugins] = previous
        end

        # The native frontend converts the entire document in one pass.
        # MetanormaInput sees both trees on the native and Ruby frontends.
        def transform(document, **)
          core = super
          plugins = Thread.current[:metanorma_block_plugins]
          preserve_blocks(document, core, plugins) if plugins
          core
        end

        private

        def preserve_blocks(document, core, plugins)
          originals = collect_nodes(document, Ceradoc::AsciiDoc::Model::Attached)
            .to_h { |block| [block.source_line, block] }
          collect_nodes(core, Ceradoc::CoreModel::Block).each do |node|
            next unless node.source_line

            # Generated children can share their parent's source line.
            model = originals.delete(node.source_line)
            preserve_block(node, model, plugins) if model
          end
        end

        def preserve_block(node, model, plugins)
          if model.is_a?(Ceradoc::AsciiDoc::Model::Admonition)
            unwrap_admonition(node)
          elsif model.respond_to?(:attributes)
            preserve_attributes(node, model.attributes, plugins)
          end
        end

        # The AsciiDoc frontend wraps a single-line note in a paragraph,
        # while the Metanorma builder expects the note's inline children.
        def unwrap_admonition(node)
          return unless node.children&.size == 1

          paragraph = node.children.first
          return unless paragraph.is_a?(Ceradoc::CoreModel::ParagraphBlock)

          node.children = paragraph.children
        end

        def preserve_attributes(node, attrs, plugins)
          return unless attrs.is_a?(Ceradoc::AsciiDoc::Model::AttributeList)

          style, *modifiers = block_style(attrs)
          return unless plugins.registered_style?(style)

          node.set_metadata("style", style)
          preserve_named_attributes(node, attrs)
          modifiers.each { |modifier| apply_modifier(node, modifier) }
        end

        def preserve_named_attributes(node, attrs)
          attrs.named.each do |attr|
            node.set_attr(attr.name, attribute_value(attr.value.first))
          end
          node.id ||= node.attr("id")
        end

        def block_style(attrs)
          positional = attrs.positional.first
          return [attribute_value(attrs["style"]).strip] unless positional

          # Ceradoc keeps the style and its shorthand in one positional.
          attribute_value(positional.value).strip.split(/(?=[#.%])/)
        end

        def apply_modifier(node, modifier)
          value = modifier[1..]
          case modifier[0]
          when "#" then node.id ||= value
          when "." then append_attribute(node, "role", value, " ")
          when "%" then append_attribute(node, "options", value, ",")
          end
        end

        def append_attribute(node, name, value, separator)
          node.set_attr(name, [node.attr(name), value].compact.join(separator))
        end

        def attribute_value(value)
          value.to_s.sub(/\A(["'])(.*)\1\z/m, '\2')
        end
      end
    end
  end
end

Ceradoc::AsciiDoc::MetanormaInput.singleton_class.prepend(
  Metanorma::Document::Plugins::AsciiDoc,
)
