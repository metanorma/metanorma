# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Builds CoreModel inline content from Metanorma inline elements.
      class Inlines
        HANDLERS = {
          "Metanorma::Document::Components::Inline::" \
          "StrongRawElement" => :bold,
          "Metanorma::Document::Components::Inline::" \
          "EmRawElement" => :italic,
          "Metanorma::Document::Components::Inline::" \
          "TtElement" => :monospace,
          "Metanorma::Document::Components::Inline::" \
          "SubElement" => :subscript,
          "Metanorma::Document::Components::Inline::" \
          "SupElement" => :superscript,
          "Metanorma::Document::Components::Inline::" \
          "SmallCapElement" => :smallcaps,
          "Metanorma::Document::Components::TextElements::" \
          "UnderlineElement" => :underline,
          "Metanorma::Document::Components::TextElements::" \
          "StrikeElement" => :strikethrough,
          "Metanorma::Document::Components::Inline::" \
          "LinkElement" => :link,
          "Metanorma::Document::Components::Inline::" \
          "XrefElement" => :xref,
          "Metanorma::Document::Components::Inline::" \
          "FnElement" => :footnote,
          "Metanorma::Document::Components::Inline::" \
          "StemInlineElement" => :stem,
          "Metanorma::Document::Components::TextElements::" \
          "StemElement" => :stem,
          "Metanorma::Document::Components::Inline::" \
          "BrElement" => :hard_break,
          "Metanorma::Document::Components::Inline::" \
          "TabElement" => :tab,
        }.freeze

        def self.squeeze(text)
          text.to_s.gsub(/[[:space:]]+/, " ").strip
        end

        def initialize(writer)
          @writer = writer
        end

        def handlers
          HANDLERS.transform_values { |name| method(name) }
        end

        def bold(model)
          Ceradoc::CoreModel::BoldElement.new(children: nodes(model))
        end

        def italic(model)
          Ceradoc::CoreModel::ItalicElement.new(children: nodes(model))
        end

        def monospace(model)
          Ceradoc::CoreModel::MonospaceElement.new(children: nodes(model))
        end

        def subscript(model)
          Ceradoc::CoreModel::SubscriptElement.new(children: nodes(model))
        end

        def superscript(model)
          Ceradoc::CoreModel::SuperscriptElement.new(children: nodes(model))
        end

        def underline(model)
          Ceradoc::CoreModel::UnderlineElement.new(children: nodes(model))
        end

        def strikethrough(model)
          Ceradoc::CoreModel::StrikethroughElement.new(children: nodes(model))
        end

        # The CoreModel has no small-caps inline; a span with the
        # `smallcap` role renders as `[smallcap]#text#`, the spelling
        # Metanorma AsciiDoc itself uses for the role.
        def smallcaps(model)
          Ceradoc::CoreModel::SpanElement.new(
            content: text_of(model),
            element_attributes: [
              Ceradoc::CoreModel::ElementAttribute.new(name: "positional",
                                                       value: "smallcap"),
            ],
          )
        end

        def link(model)
          Ceradoc::CoreModel::LinkElement.new(
            target: Fields.fetch(model, :target),
            children: nodes(model),
          )
        end

        def xref(model)
          target = Fields.fetch(model, :target).to_s
          label = Inlines.squeeze(text_of(model))
          Ceradoc::CoreModel::CrossReferenceElement.new(
            target: target,
            content: label.empty? || label == target ? nil : label,
          )
        end

        def footnote(model)
          Ceradoc::CoreModel::FootnoteElement.new(
            target: Fields.anchor_id(model),
            content: Inlines.squeeze(footnote_text(model)),
          )
        end

        def stem(model)
          language, source = stem_parts(model)
          Ceradoc::CoreModel::StemElement.new(stem_type: language,
                                              content: source)
        end

        def hard_break(_model)
          Ceradoc::CoreModel::HardLineBreakElement.new
        end

        def tab(_model)
          Ceradoc::CoreModel::TextContent.new(text: " ")
        end

        # Inline nodes for a model's mixed content, in document order.
        def nodes(model)
          result = []
          Fields.each_child(model) do |child|
            result << if child.is_a?(String)
                        Ceradoc::CoreModel::TextContent.new(text: child)
                      else
                        @writer.convert_inline(child)
                      end
          end
          result
        end

        # Plain display text of a model node (headings, captions, reference
        # text): mixed content with formatting and links reduced to text.
        def text_of(node)
          case node
          when nil then ""
          when String then node
          when Array then node.map { |item| text_of(item) }.join
          else node_text(node)
          end
        end

        # @return [Array(String, String)] the AsciiDoc stem macro name
        #   ("stem" or "asciimath") and the formula source
        def stem_parts(model)
          return ["stem", ""] if model.nil?

          asciimath = Fields.fetch(model, :asciimath)
          latexmath = Fields.fetch(model, :latexmath)
          source = math_source(asciimath) || math_source(latexmath) ||
            plain_stem_text(model)
          [stem_language(model, asciimath, latexmath), source]
        end

        private

        def stem_language(model, asciimath, latexmath)
          type = Fields.fetch(model, :stem_type).to_s
          if type.match?(/asciimath/i) || (asciimath && latexmath.nil?)
            "asciimath"
          else
            "stem"
          end
        end

        def plain_stem_text(model)
          text = Array(Fields.fetch(model, :text)).join.strip
          text.empty? ? Inlines.squeeze(text_of(model)) : text
        end

        def node_text(node)
          return "" unless node.is_a?(Lutaml::Model::Serializable)

          if node.element_order.is_a?(Array) && !node.element_order.empty?
            parts = []
            node.each_mixed_content { |child| parts << text_of(child) }
            return parts.join unless parts.empty?
          end
          attribute_text(node)
        end

        def attribute_text(node)
          text_attribute(node) || nested_attribute(node) || ""
        end

        def text_attribute(node)
          Fields::TEXT_ATTRIBUTES.each do |name|
            next unless node.class.attributes.key?(name)

            text = text_of(Fields.fetch(node, name))
            return text unless text.empty?
          end
          nil
        end

        def nested_attribute(node)
          node.class.attributes.each_key do |name|
            next if Fields::TEXT_ATTRIBUTES.include?(name)

            text = nested_text(Fields.fetch(node, name))
            return text unless text.nil? || text.empty?
          end
          nil
        end

        def nested_text(value)
          case value
          when Lutaml::Model::Serializable
            text_of(value)
          when Array
            items = value.grep(Lutaml::Model::Serializable)
            items.empty? ? nil : text_of(items)
          end
        end

        def math_source(element)
          return nil if element.nil?

          value = Fields.fetch(element, :value)
          value = Fields.fetch(element, :text) if value.to_s.strip.empty?
          text = value.to_s.strip
          text.empty? ? nil : text
        end

        def footnote_text(model)
          parts = []
          Fields.each_child(model) do |child|
            text = Inlines.squeeze(text_of(child))
            parts << text unless text.empty?
          end
          parts.join(" ")
        end
      end
    end
  end
end
