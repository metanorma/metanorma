# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
    # Normalises Ceradoc's AsciiDoc CoreModel for semantic document output:
    # clears frontend-generated section IDs when the authored source carries
    # none, drops the display text of bare cross references, and applies the
    # typographic substitutions to the text runs. Source and CoreModel shapes
    # can diverge after include resolution; in that case the pairing-based
    # normalisations are skipped rather than rejecting the document.
    module AsciiDocInput
      module_function

      def transform(document, core: nil)
        core ||= ::Ceradoc::AsciiDoc::Transform::ToCoreModel.transform(document)
        sections(document, core)
        cross_references(document, core)
        replacements(core)
        core
      end

      def sections(source, core)
        source_sections = Array(source.sections).grep(::Ceradoc::AsciiDoc::Model::Section)
        core_sections = Array(core.children).grep(::Ceradoc::CoreModel::SectionElement)
        return if source_sections.size != core_sections.size

        source_sections.zip(core_sections).each do |original, converted|
          converted.id = nil if original.id.nil?
          sections(original, converted)
        end
      end

      def cross_references(source, core)
        originals = collect_nodes(source, ::Ceradoc::AsciiDoc::Model::Inline::CrossReference)
        converted = collect_nodes(core, ::Ceradoc::CoreModel::CrossReferenceElement)
        return if originals.size != converted.size

        originals.zip(converted).each do |original, node|
          node.content = nil if Array(original.args).empty?
        end
      end

      # The typographic substitutions on the text runs of the source (the
      # formatted spans, titles, verbatim and stem content are substituted
      # differently in AsciiDoc and are left alone).
      def replacements(core)
        collect_nodes(core, ::Ceradoc::CoreModel::TextContent).each do |node|
          node.text = AsciiDocReplacements.apply(node.text)
        end
      end

      def collect_nodes(node, klass, seen = {}.compare_by_identity)
        return [] if seen[node]

        seen[node] = true
        return node.flat_map { |child| collect_nodes(child, klass, seen) } if node.is_a?(Array)
        return [] unless node.is_a?(Lutaml::Model::Serializable)

        out = node.is_a?(klass) ? [node] : []
        node.class.attributes.each_key do |name|
          value = node.public_send(name)
          next unless value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)

          out.concat(collect_nodes(value, klass, seen))
        end
        out
      end
      private_class_method :sections, :cross_references, :replacements,
                           :collect_nodes
    end
    end
  end
end
