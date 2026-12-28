# frozen_string_literal: true

require "moxml"

module Metanorma
  module Docx
    # Adds the styles of a StyleMapping to a document's styles part.
    #
    # The basic converter ships no template DOCX: it starts from a blank
    # Uniword document (Normal, Heading1-9, Emphasis, Strong) and defines
    # every other styleId the mapping names here, so no pStyle/rStyle in
    # the output points at a style the package lacks. A style the
    # document already has is left as it is.
    class StyleSheet
      W_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

      def initialize(mapping)
        @mapping = mapping
      end

      # Define the missing styles on +document+ (a DocumentRoot).
      def apply(document)
        styles = document.styles_configuration
        @mapping.style_definitions.each do |style_id, props|
          next if styles.style_by_id(style_id)

          styles.add_style(build_style(style_id, props || {}))
        end
        document
      end

      private

      def build_style(style_id, props)
        Uniword::Wordprocessingml::Style.from_xml(style_xml(style_id, props))
      end

      def style_xml(style_id, props)
        type = props.fetch("type", "paragraph")
        document = Moxml::Builder.new(Moxml.new).build do |xml|
          xml["w"].style("xmlns:w" => W_NS, "w:type" => type,
                         "w:styleId" => style_id) do
            emit_all(xml, header_children(style_id, type, props))
            emit(xml, "pPr", paragraph_children(props)) if type == "paragraph"
            emit(xml, "rPr", run_children(props))
          end
        end
        document.root.to_xml
      end

      def header_children(style_id, type, props)
        base = type == "character" ? "DefaultParagraphFont" : "Normal"
        [["name", { "w:val" => props.fetch("name", style_id) }],
         ["basedOn", { "w:val" => props.fetch("based_on", base) }],
         ["qFormat", {}]]
      end

      # pPr children, in the order the OOXML schema wants them.
      def paragraph_children(props)
        [(["keepNext", {}] if props["keep_next"]),
         attr_element("spacing", props, "spacing_before" => "w:before",
                                        "spacing_after" => "w:after"),
         attr_element("ind", props, "indent_left" => "w:left",
                                    "indent_hanging" => "w:hanging"),
         attr_element("jc", props, "align" => "w:val"),
         attr_element("outlineLvl", props, "outline_level" => "w:val")]
          .compact
      end

      # rPr children, in the order the OOXML schema wants them.
      def run_children(props)
        [font_element(props["font"]),
         (["b", {}] if props["bold"]),
         (["i", {}] if props["italic"]),
         attr_element("color", props, "color" => "w:val"),
         size_element(props["size"])].compact
      end

      def font_element(name)
        return unless name

        ["rFonts", { "w:ascii" => name, "w:hAnsi" => name, "w:cs" => name }]
      end

      # Sizes are given in points; OOXML counts half-points.
      def size_element(points)
        ["sz", { "w:val" => (points.to_f * 2).round }] if points
      end

      # [name, attributes] for the props in +keys+ (prop => attribute),
      # or nil when none is set.
      def attr_element(name, props, keys)
        attrs = keys.each_with_object({}) do |(key, attr), acc|
          acc[attr] = props[key] if props.key?(key)
        end
        [name, attrs] unless attrs.empty?
      end

      def emit(xml, wrapper, children)
        return if children.empty?

        xml["w"].send(wrapper) { emit_all(xml, children) }
      end

      def emit_all(xml, children)
        children.each { |name, attrs| xml["w"].send(name, attrs) }
      end
    end
  end
end
