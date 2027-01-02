# frozen_string_literal: true

require "crass"
require "moxml"
require_relative "../../image"
require_relative "../reference"

module Metanorma
  module Document
    class Builder
      # The legacy image cleanup's SVG handling: an SVG image file is read
      # into the image element as raw inline markup, then duplicate IDs and
      # CSS class names across the document's SVGs are disambiguated with
      # per-position suffixes. The model path carries the raw SVG in the
      # image model's `inline_svg` field; this pass applies the same
      # disambiguation to that field on the model tree.
      module SvgImages
        SVG_PROLOG_RE = /\A\s*(<\?xml[^>]*\?>\s*)?(<!DOCTYPE[^>]*(?:\[[^\]]*\])?>\s*)?/u.freeze
        private_constant :SVG_PROLOG_RE

        module_function

        # The raw SVG file content (XML prolog stripped) an image source
        # points to, or nil when the source is not an SVG file. The source
        # SVG is validated and deterministically repaired through the
        # Claricle/Eikogram pipeline before it is embedded: an XML 1.0
        # illegal character or a malformed document never reaches
        # Moxml.parse, and an unrepairable file embeds nothing rather than
        # crashing the build (the validation stage reports it with the
        # asset path and position).
        def inline_content(source, localdir)
          source = source.to_s
          return nil if source.empty? || source.start_with?("data:")

          base = localdir.to_s
          base = "#{base}/" unless base.empty? || base.end_with?("/")
          path = ::Metanorma::Image.svgmap_rewrite_path(source, base)
          return nil unless File.file?(path)

          types = ::MIME::Types.type_for(path)
          return nil unless types.first && types.first.to_s == "image/svg+xml"

          result = svg_reference_result(path)
          content = result.content || (result.valid? ? File.read(path, encoding: "utf-8") : nil)
          return nil unless content

          # The repaired content is SVG XML text: normalize any binary
          # (ASCII-8BIT) repair output before matching the UTF-8 prolog.
          content.dup.force_encoding(Encoding::UTF_8).sub(SVG_PROLOG_RE, "")
        rescue StandardError
          nil
        end

        def svg_reference_result(path)
          node = ::Metanorma::Document::Reference::Node.new(target: path)
          node.validate!(repair: true, include_content: true)
        end

        def cleanup!(root, nodes = nil)
          if nodes.nil?
            nodes = []
            collect(root, nodes, {}.compare_by_identity)
          end
          return if nodes.empty?

          docs = nodes.map do |node|
            Moxml.parse(node.inline_svg)
          end
          svg_elements = []
          docs.each do |doc|
            find_svgs(doc.root, svg_elements)
          end
          duplicate_ids = duplicate_svg_ids(svg_elements)
          svg_elements.each_with_index do |svg, index|
            rewrite_svg_ids!(svg, index, duplicate_ids)
          end
          suffix_svg_styles(svg_elements)
          nodes.each_with_index do |node, index|
            node.inline_svg = docs[index].root.to_xml
          end
        end

        ITEM_DATA_ATTRIBUTES = %i[
          formattedref edition status medium size validity ext docidentifier
          contributor date version note language locale script copyright
          series place price extent accesslocation license classification
          keyword depiction title abstract source relation
        ].freeze
        private_constant :ITEM_DATA_ATTRIBUTES

        def collect(node, out, seen)
          return if node.nil? || seen[node]

          if node.is_a?(Array)
            node.each { |child| collect(child, out, seen) }
            return
          end
          if node.is_a?(::Relaton::Bib::ItemData)
            seen[node] = true
            ITEM_DATA_ATTRIBUTES.each do |name|
              collect(node.public_send(name), out, seen)
            end
            return
          end
          return unless node.is_a?(Lutaml::Model::Serializable)

          seen[node] = true
          if node.class.attributes.key?(:inline_svg)
            value = node.inline_svg
            out << node if value.is_a?(String) && !value.empty?
          end
          mapping = node.class.mappings_for(:xml)
          mapping.elements.each do |rule|
            name = rule.to
            next if name.nil?

            value = node.public_send(name)
            collect(value, out, seen)
          end
        rescue NoMethodError
          nil
        end

        def find_svgs(node, out)
          return unless node.element?
          return unless node.name.to_s.split(":").last == "svg"

          out << node
          node.children.each { |child| find_svgs(child, out) }
        end

        def duplicate_svg_ids(svg_elements)
          counts = Hash.new(0)
          svg_elements.each do |svg|
            each_element(svg) do |element|
              id = element["id"]
              counts[id] += 1 if id && !id.empty?
            end
          end
          counts.select { |_, count| count > 1 }.keys.to_h { |id| [id, true] }
        end

        def rewrite_svg_ids!(svg, index, ids)
          rewritten = ::Metanorma::Image
            .disambiguate_ids(svg.to_xml, "_inject_#{index}", ids)
            .sub(/\A<\?xml[^>]*\?>\s*/, "")
          doc = Moxml.parse(rewritten)
          replace_svg_node(svg, doc.root)
          each_element(doc.root) do |element|
            id = element["id"]
            ids[id] = true if id && !id.empty?
          end
        end

        # Replace the node's own content with the rewritten SVG root; Moxml
        # has no parent-replace primitive across document owners, so copy
        # the rewritten root's attributes and children into the live node.
        def replace_svg_node(svg, rewritten)
          svg.attributes.map(&:qualified_name).each { |name| svg.delete(name) }
          rewritten.attributes.each do |attribute|
            svg[attribute.qualified_name] = attribute.value
          end
          svg.children.to_a.each(&:remove)
          rewritten.children.to_a.each { |child| svg << child }
        end

        def suffix_svg_styles(svg_elements)
          style_index = 0
          svg_elements.each do |svg|
            style = svg.children.find do |child|
              child.element? && child.name.to_s.split(":").last == "style"
            end
            next unless style

            suffix_svg_style!(svg, style, style_index)
            style_index += 1
          end
        end

        def suffix_svg_style!(svg, style, index)
          tree = Crass.parse(style.text)
          tree.each { |node| suffix_css_style(node, index) }
          style.children = Crass::Parser.stringify(tree)
          each_element(svg) do |element|
            class_attr = element["class"]
            next if class_attr.nil? || class_attr.empty?

            element["class"] = class_attr.split(/\s+/)
              .map { |name| "#{name}_inject_#{index}" }.join(" ")
          end
        end

        def suffix_css_style(node, index)
          return unless node[:node] == :style_rule &&
            node[:selector].to_s.match?(/\./)

          selector = node[:selector][:value].to_s
          node[:selector] = Crass.parse(
            selector.gsub(/([^.\s]*\.\S+)/, "\\1_inject_#{index}") + " {}",
          ).first[:selector]
        end

        def each_element(node, &block)
          return unless node.element?

          yield node
          node.children.each { |child| each_element(child, &block) }
        end
      end
    end
  end
end
