# frozen_string_literal: true

require "ceradoc/asciidoc"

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

        # Capture attributes while the parsed block and its CoreModel
        # counterpart are paired, before Ceradoc discards the header.
        def transform(model)
          node = super
          plugins = Thread.current[:metanorma_block_plugins]
          return node unless plugins && node.is_a?(Ceradoc::CoreModel::Block)

          if model.is_a?(Ceradoc::AsciiDoc::Model::Admonition)
            unwrap_admonition(node)
          elsif model.respond_to?(:attributes)
            preserve_attributes(node, model.attributes, plugins)
          end
          node
        end

        private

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

          style = attribute_value(block_style(attrs))
          return unless plugins.registered_style?(style)

          node.set_metadata("style", style)
          attrs.named.each do |attr|
            node.set_attr(attr.name, attribute_value(attr.value.first))
          end
        end

        def block_style(attrs)
          attrs.positional.first&.value || attrs["style"]
        end

        def attribute_value(value)
          value.to_s.sub(/\A(["'])(.*)\1\z/m, '\2')
        end
      end
    end
  end
end

Ceradoc::AsciiDoc::Transform::ToCoreModel.singleton_class.prepend(
  Metanorma::Document::Plugins::AsciiDoc,
)
