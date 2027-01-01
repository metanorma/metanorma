# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Builds CoreModel lists (unordered, ordered, definition) from
      # Metanorma list models. A Metanorma terminology entry (`Term`)
      # becomes a one-item definition list: AsciiDoc spells terminology
      # as a definition list.
      class Lists
        HANDLERS = {
          "Metanorma::Document::Components::Lists::" \
          "UnorderedList" => :unordered_list,
          "Metanorma::Document::Components::Lists::" \
          "OrderedList" => :ordered_list,
          "Metanorma::Document::Components::Lists::" \
          "DefinitionList" => :definition_list,
          "Metanorma::Standoc::Document::Terms::" \
          "Term" => :term,
        }.freeze

        PARAGRAPH_CLASS =
          Metanorma::Document::Components::Paragraphs::ParagraphBlock
        LIST_ITEM_CLASS =
          Metanorma::Document::Components::Lists::ListItem
        DT_CLASS = Metanorma::Document::Components::Lists::DtElement
        DD_CLASS = Metanorma::Document::Components::Lists::DdElement
        DEFINITION_LIST_CLASS =
          Metanorma::Document::Components::Lists::DefinitionList
        private_constant :PARAGRAPH_CLASS, :LIST_ITEM_CLASS, :DT_CLASS,
                         :DD_CLASS, :DEFINITION_LIST_CLASS

        def initialize(writer)
          @writer = writer
        end

        def handlers
          HANDLERS.transform_values { |name| method(name) }
        end

        def unordered_list(model)
          list_block(model, "unordered")
        end

        def ordered_list(model)
          start = Fields.fetch(model, :start).to_i
          list_block(model, "ordered", start: start.positive? ? start : nil)
        end

        def definition_list(model)
          Ceradoc::CoreModel::DefinitionList.new(
            id: Fields.anchor_id(model),
            title: @writer.caption(model),
            items: definition_items(model),
          )
        end

        def term(model)
          Ceradoc::CoreModel::DefinitionList.new(
            items: [
              Ceradoc::CoreModel::DefinitionItem.new(
                terms: [term_name(model)].reject(&:empty?),
                definitions: term_definitions(model),
              ),
            ],
          )
        end

        private

        def list_block(model, marker_type, start: nil)
          Ceradoc::CoreModel::ListBlock.new(
            id: Fields.anchor_id(model),
            title: @writer.caption(model),
            marker_type: marker_type,
            start: start,
            items: list_items(model),
          )
        end

        def list_items(model)
          items = []
          Fields.each_child(model) do |child|
            items << list_item(child) if child.is_a?(LIST_ITEM_CLASS)
          end
          items
        end

        def list_item(model)
          Ceradoc::CoreModel::ListItem.new(
            id: Fields.anchor_id(model),
            children: item_children(model),
          )
        end

        def item_children(model)
          result = []
          Fields.each_child(model) do |child|
            result.concat(item_nodes(child))
          end
          result
        end

        def item_nodes(child)
          if paragraph?(child)
            @writer.inline_nodes(child)
          else
            [item_node(child)]
          end
        end

        def item_node(child)
          if child.is_a?(String)
            Ceradoc::CoreModel::TextContent.new(text: child)
          elsif @writer.block_handler(child)
            @writer.convert_block(child)
          else
            @writer.convert_inline(child)
          end
        end

        def paragraph?(node)
          node.is_a?(PARAGRAPH_CLASS)
        end

        def definition_items(model)
          items = []
          Fields.each_child(model) do |child|
            definition_child(child, items)
          end
          items
        end

        def definition_child(child, items)
          if child.is_a?(DT_CLASS)
            items << Ceradoc::CoreModel::DefinitionItem.new(
              terms: [Inlines.squeeze(@writer.text_of(child))],
              definitions: [],
            )
          elsif child.is_a?(DD_CLASS) && !items.empty?
            add_definition(items.last, child)
          end
        end

        def add_definition(item, description)
          text = description_text(description)
          item.definitions = Array(item.definitions) + [text] unless text.empty?
          nested = Fields.array(description, :dl).first
          item.nested = definition_list(nested) if nested && item.nested.nil?
        end

        def description_text(description)
          parts = []
          Fields.each_child(description) do |child|
            next if child.is_a?(String) && child.strip.empty?
            next if child.is_a?(DEFINITION_LIST_CLASS)

            text = @writer.text_of(child).strip
            parts << text unless text.empty?
          end
          Inlines.squeeze(parts.join(" "))
        end

        def term_name(model)
          designation = first_designation(model)
          designation ? Inlines.squeeze(@writer.text_of(designation)) : ""
        end

        def first_designation(model)
          Fields.array(model, :preferred).first ||
            Fields.array(model, :admitted).first ||
            Fields.array(model, :deprecates).first
        end

        def term_definitions(model)
          Fields.array(model, :definition).filter_map do |definition|
            text = term_definition_text(definition)
            text unless text.empty?
          end
        end

        def term_definition_text(definition)
          verbal = Fields.fetch(definition, :verbalexpression)
          text = verbal ? blocks_text(verbal) : ""
          text = blocks_text(definition) if text.empty?
          text
        end

        def blocks_text(node)
          parts = []
          Fields.each_child(node) do |child|
            next if child.is_a?(String) && child.strip.empty?

            text = @writer.text_of(child).strip
            parts << text unless text.empty?
          end
          Inlines.squeeze(parts.join(" "))
        end
      end
    end
  end
end
