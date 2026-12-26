# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class Markdown < Format
          # The Markdown -> CoreModel semantic shaping Metanorma needs, on
          # top of Ceradoc's format-agnostic ToCoreModel: Ceradoc parses
          # Markdown and knows nothing of Metanorma, so the Metanorma
          # shapes (stems, cross references, admonitions, attribute lists,
          # frontmatter) live here. The mapping reads Ceradoc's Markdown
          # model; no markup is re-parsed.
          class Transform < ::Ceradoc::Markdown::Transform::ToCoreModel
            class << self
              include ::Ceradoc::Markdown::Transform::TextExtraction

              def transform(model)
                result = semantic_transform(model)
                if model.is_a?(::Ceradoc::Markdown::Base) &&
                    result.is_a?(::Ceradoc::CoreModel::Base)
                  result.id = model.id if model.id
                  attrs = element_attributes_of(model)
                  result.element_attributes = attrs unless attrs.empty?
                end
                result.start = model.start_number if model.is_a?(::Ceradoc::Markdown::List) && model.ordered
                result.caption = model.title if model.is_a?(::Ceradoc::Markdown::Image)
                result
              end

              private

              def semantic_transform(model)
                case model
                when ::Ceradoc::Markdown::Document
                  transform_document(model)
                when ::Ceradoc::Markdown::Paragraph
                  transform_paragraph(model)
                when ::Ceradoc::Markdown::Math
                  transform_math(model)
                when ::Ceradoc::Markdown::CrossReference
                  ::Ceradoc::CoreModel::CrossReferenceElement.new(target: model.target, content: model.text)
                when ::Ceradoc::Markdown::HardLineBreak
                  ::Ceradoc::CoreModel::HardLineBreakElement.new
                when ::Ceradoc::Markdown::Admonition
                  ::Ceradoc::CoreModel::AnnotationBlock.new(
                    annotation_type: model.admonition_type, title: model.title,
                    content: model.content,
                    children: transform_children(model.children)
                  )
                when ::Ceradoc::Markdown::ExampleBlock
                  ::Ceradoc::CoreModel::ExampleBlock.new(
                    title: model.caption, content: model.content,
                    children: transform_children(model.children)
                  )
                when ::Ceradoc::Markdown::Extension
                  ::Ceradoc::CoreModel::Block.new(block_semantic_type: "markdown_extension:#{model.name}",
                                       content: model.content)
                when ::Ceradoc::Markdown::ExtensionBlock
                  ::Ceradoc::CoreModel::Block.new(block_semantic_type: model.name, content: model.content)
                when ::Ceradoc::Markdown::Blockquote
                  inner = transform(::Ceradoc::Markdown.parse(model.content.to_s))
                  ::Ceradoc::CoreModel::QuoteBlock.new(children: inner.children)
                when ::Ceradoc::Markdown::Table
                  transform_table(model)
                when ::Ceradoc::Markdown::Emphasis
                  transform_inline(model, "italic")
                when ::Ceradoc::Markdown::Strong
                  transform_inline(model, "bold")
                when ::Ceradoc::Markdown::Code
                  transform_inline(model, "monospace")
                when ::Ceradoc::Markdown::Highlight
                  transform_inline(model, "highlight")
                when ::Ceradoc::Markdown::Strikethrough
                  transform_inline(model, "strikethrough")
                else
                  ::Ceradoc::Markdown::Transform::ToCoreModel.transform(model)
                end
              end

              def transform_document(doc)
                children = []
                pending = nil
                Array(doc.blocks).each do |block|
                  if block.is_a?(::Ceradoc::Markdown::AttributeList)
                    if block.name
                      raise UnsupportedNode,
                            "Attribute list definitions are not representable at markdown/attributes"
                    end

                    if (previous = children.last)
                      apply_attribute_list(previous, block)
                    else
                      pending = pending ? pending.merge(block) : block
                    end
                  else
                    node = transform(block)
                    if pending
                      apply_attribute_list(node, pending)
                      pending = nil
                    end
                    children << node
                  end
                end
                ::Ceradoc::CoreModel::DocumentElement.new(
                  id: doc.id, title: extract_title(doc),
                  children: prepend_frontmatter(children, doc.frontmatter)
                )
              end

              def transform_paragraph(model)
                children = inline_nodes(Array(model.children))
                if children.one? && children.first.is_a?(::Ceradoc::CoreModel::Image)
                  children.first
                else
                  ::Ceradoc::CoreModel::ParagraphBlock.new(content: model.text, children: children)
                end
              end

              def transform_math(model)
                if model.inline?
                  ::Ceradoc::CoreModel::StemElement.new(content: model.content, stem_type: "LaTeX")
                else
                  ::Ceradoc::CoreModel::StemBlock.new(content: model.content.to_s.sub(/\r?\n\z/, ""),
                                           language: "latex")
                end
              end

              def transform_children(nodes)
                Array(nodes).map { |child| transform(child) }
              end

              def apply_attribute_list(target, block)
                if block.id && !block.id.to_s.empty?
                  if target.id && target.id != block.id
                    raise UnsupportedNode,
                          "Conflicting Markdown block IDs at markdown/attributes"
                  end

                  target.id = block.id
                end
                attrs = element_attributes_of(block)
                return if attrs.empty?

                target.element_attributes = Array(target.element_attributes) + attrs
              end

              # Named attributes plus the element classes, as CoreModel
              # element attributes.
              def element_attributes_of(model)
                attrs = Array(model.attributes).map do |nv|
                  ::Ceradoc::CoreModel::ElementAttribute.new(name: nv.name, value: nv.value)
                end
                attrs + Array(model.classes).map do |cls|
                  ::Ceradoc::CoreModel::ElementAttribute.new(name: "class", value: cls)
                end
              end

              # Ceradoc's inline model children -> CoreModel inline elements.
              def inline_nodes(children)
                Array(children).map { |child| inline_node(child) }
              end

              def inline_node(node)
                case node
                when ::Ceradoc::Markdown::Text
                  text_content(node.content.to_s)
                when ::Ceradoc::Markdown::Link
                  link_element(node)
                when ::Ceradoc::Markdown::Image
                  ::Ceradoc::CoreModel::Image.new(src: node.src.to_s, alt: node.alt.to_s)
                when ::Ceradoc::Markdown::Strong
                  ::Ceradoc::CoreModel::BoldElement.new(children: inline_text(node.text))
                when ::Ceradoc::Markdown::Emphasis
                  ::Ceradoc::CoreModel::ItalicElement.new(children: inline_text(node.text))
                when ::Ceradoc::Markdown::Code
                  ::Ceradoc::CoreModel::MonospaceElement.new(content: node.text.to_s)
                when ::Ceradoc::Markdown::CrossReference
                  ::Ceradoc::CoreModel::CrossReferenceElement.new(target: node.target,
                                                       content: node.text)
                when ::Ceradoc::Markdown::HardLineBreak
                  ::Ceradoc::CoreModel::HardLineBreakElement.new
                else
                  transform(node)
                end
              end

              def link_element(node)
                url = node.url.to_s
                label = node.text.to_s
                children = label.empty? ? [] : inline_text(label)
                if url.start_with?("#")
                  ::Ceradoc::CoreModel::CrossReferenceElement.new(target: url.delete_prefix("#"),
                                                       children: children)
                else
                  ::Ceradoc::CoreModel::LinkElement.new(target: url, children: children)
                end
              end

              # Text runs carry no markup the semantic grammar admits: a
              # link or image that did not parse, a footnote reference,
              # display math or an XML/HTML tag would otherwise be emitted
              # as literal text.
              UNSUPPORTED_TEXT = %r{\]\(|\[\^|\$\$.*\$\$|<[A-Za-z!/][^>]*>}m
              private_constant :UNSUPPORTED_TEXT

              def text_content(text)
                if text.match?(UNSUPPORTED_TEXT)
                  raise UnsupportedNode,
                        "Markdown inline syntax is outside the semantic grammar at markdown/inline"
                end

                ::Ceradoc::CoreModel::TextContent.new(text: text)
              end

              # Inline markup inside a label or emphasis run arrives as its
              # raw text; Ceradoc's parser turns it into the inline model.
              def inline_text(text)
                source = text.to_s
                return [] if source.empty?

                doc = ::Ceradoc::Markdown.parse(source)
                block = Array(doc.blocks).first
                return inline_nodes(block.children) if block.is_a?(::Ceradoc::Markdown::Paragraph)

                [text_content(source)]
              end

              def transform_table(model)
                result = ::Ceradoc::Markdown::Transform::ToCoreModel.transform(model)
                Array(result.rows).each do |row|
                  Array(row.cells).each { |cell| cell.children = inline_text(cell.content) }
                end
                result
              end

              def transform_inline(model, format_type)
                result = ::Ceradoc::Markdown::Transform::ToCoreModel.transform(model)
                # Code spans carry literal text; other marks can nest inline nodes.
                result.children = inline_text(model.text) unless format_type == "monospace"
                result
              end

              def extract_title(doc)
                first_block = Array(doc.blocks).first
                return extract_text(first_block.text) if first_block.is_a?(::Ceradoc::Markdown::Heading)

                nil
              end

              def prepend_frontmatter(children, frontmatter_text)
                return children if frontmatter_text.nil? || frontmatter_text.strip.empty?

                block = ::Ceradoc::CoreModel::FrontmatterBlock::Codec.from_yaml(frontmatter_text)
                [block, *children]
              end
            end
          end
        end
      end
    end
  end
end
