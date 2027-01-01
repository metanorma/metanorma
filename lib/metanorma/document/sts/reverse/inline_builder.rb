# frozen_string_literal: true

module Metanorma
  module Document
    module Sts
      module Reverse
        # Builds Metanorma inline content (paragraphs, titles and the
        # inline vocabulary) from the sts-ruby typed models. Content is
        # walked in the parsed document order through each_mixed_content;
        # text runs and inline elements are appended through the target
        # model's one-argument attribute calls so lutaml-model records
        # their order for mixed-content serialization.
        class InlineBuilder < Builder
          # Target class name => text carrier attribute when it is not
          # the default +text+.
          TEXT_ATTR_BY_CLASS = {
            "SubElement" => :content,
            "LinkElement" => :content,
            "DtElement" => :content,
            "ListItem" => :content_text,
            "FormattedString" => :value,
          }.freeze

          TEXT_ATTR_FALLBACKS = %i[text content content_text value].freeze

          FRAMED_ATTRIBUTES = {
            "Bold" => :strong,
            "Italic" => :em,
            "Monospace" => :tt,
            "Sub" => :sub,
            "Sup" => :sup,
          }.freeze

          # Build a Metanorma paragraph block from an STS paragraph.
          def paragraph(source)
            return nil unless source.is_a?(Lutaml::Model::Serializable)

            Metanorma::Document::Components::Paragraphs::ParagraphBlock
              .new do |para|
                apply_id(para, source)
                walk(source, para)
              end
          end

          # Build a Metanorma title element from an STS title.
          def title(source)
            return nil unless source.is_a?(Lutaml::Model::Serializable)

            Metanorma::Document::Components::Inline::TitleWithAnnotationElement
              .new do |title|
                apply_id(title, source)
                walk(source, title)
              end
          end

          # Walk an STS node's content into +target+.
          def walk(source, target)
            return target if source.nil? || target.nil?
            return target unless source.is_a?(Lutaml::Model::Serializable)

            yielded = false
            source.each_mixed_content do |item|
              yielded = true unless item.nil?
              append_item(item, target)
            end
            append_text(target, TextExtractor.text(source)) unless yielded
            target
          end

          private

          def apply_id(target, source)
            id = field(source, :id)
            target.id = id if present?(id)
          end

          def append_item(item, target)
            return if item.nil?
            return append_text(target, item) if item.is_a?(String)
            return unless item.is_a?(Lutaml::Model::Serializable)

            name = item.class.name.split("::").last
            attr = FRAMED_ATTRIBUTES[name]
            return append_framed(target, item, attr) if attr

            append_special(item, target, name)
          end

          def append_framed(target, item, attr)
            append_inline(target, attr, build_framed(item, attr))
          end

          def append_special(item, target, name)
            case name
            when "Xref" then append_inline(target, :xref, build_xref(item))
            when "ExtLink" then append_inline(target, :link, build_link(item))
            when "InlineFormula", "TexMath"
              append_inline(target, :stem, build_stem(item))
            when "Fn" then append_inline(target, :fn, build_fn(item))
            else append_misc(item, target, name)
            end
          end

          def append_misc(item, target, name)
            if name == "Break"
              append_inline(target, :br, build_break)
            else
              append_other(item, target, name)
            end
          end

          def append_other(item, target, name)
            if %w[StyledContent Paragraph Title].include?(name)
              walk(item, target)
            else
              append_text(target, TextExtractor.text(item))
            end
          end

          def append_inline(target, attr, model)
            return if model.nil?

            if target.class.attributes.key?(attr)
              begin
                target.public_send(attr, model)
                return
              rescue StandardError
                nil
              end
            end
            append_text(target, TextExtractor.text(model))
          end

          def append_text(target, text)
            return if text.nil? || text.empty?

            attr = text_attr_for(target)
            target.public_send(attr, text) if attr
          end

          def text_attr_for(target)
            class_name = target.class.name.split("::").last
            declared = TEXT_ATTR_BY_CLASS[class_name]
            return declared if declared && slot?(target, declared)

            TEXT_ATTR_FALLBACKS.find { |name| slot?(target, name) }
          end

          def slot?(target, name)
            target.class.attributes.key?(name)
          end

          def build_framed(source, kind)
            framed_class(kind).new do |element|
              walk(source, element)
            end
          end

          def framed_class(kind)
            case kind
            when :strong then strong_element_class
            when :em then em_element_class
            when :tt then tt_element_class
            when :sub then sub_element_class
            else sup_element_class
            end
          end

          def strong_element_class
            Metanorma::Document::Components::Inline::StrongRawElement
          end

          def em_element_class
            Metanorma::Document::Components::Inline::EmRawElement
          end

          def tt_element_class
            Metanorma::Document::Components::Inline::TtElement
          end

          def sub_element_class
            Metanorma::Document::Components::Inline::SubElement
          end

          def sup_element_class
            Metanorma::Document::Components::Inline::SupElement
          end

          def build_xref(source)
            Metanorma::Document::Components::Inline::XrefElement.new do |xref|
              apply_xref_identity(xref, source)
              apply_xref_text(xref, source)
            end
          end

          def apply_xref_identity(xref, source)
            apply_id(xref, source)
            rid = field(source, :rid)
            xref.target = rid if present?(rid)
          end

          def apply_xref_text(xref, source)
            text = xref_text(source)
            xref.text text unless text.empty?
          end

          def xref_text(source)
            text = TextExtractor.text(field(source, :value))
            text.empty? ? TextExtractor.text(field(source, :content)) : text
          end

          def build_link(source)
            href = field(source, :href) || field(source, :xlink_href)
            visible = link_text(source, href)
            Metanorma::Document::Components::Inline::LinkElement
              .new do |link|
                link.target = href.to_s if present?(href)
                link.content visible unless visible.empty?
              end
          end

          def link_text(source, href)
            visible = TextExtractor.text(source)
            if visible.strip.empty? && present?(href)
              href.to_s
            else
              visible
            end
          end

          def build_stem(source)
            text = TextExtractor.text(source).strip
            return nil if text.empty?

            Metanorma::Document::Components::Inline::StemInlineElement
              .new do |stem|
                stem.stem_type = "AsciiMath"
                stem.text text
              end
          end

          def build_fn(source)
            paragraphs = Array(field(source, :paragraph))
            return nil if paragraphs.empty?

            Metanorma::Document::Components::Inline::FnElement.new do |fn|
              apply_id(fn, source)
              paragraphs.each { |para| append_fn_paragraph(fn, para) }
            end
          end

          def append_fn_paragraph(fn_element, para)
            built = paragraph(para)
            fn_element.p built if built
          end

          def build_break
            Metanorma::Document::Components::Inline::BrElement.new
          end
        end
      end
    end
  end
end
