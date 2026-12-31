# frozen_string_literal: true

require "ceradoc"

module Metanorma
  module Document
    # Ceradoc's native AsciiDoc materializer rejects a list in a list
    # item's continuation blocks: the wire shape permits only paragraphs
    # and block nodes in `attached`, while the list belongs in the item's
    # `nested` slot. Move such lists before lutaml loads the item.
    module AsciiDocNativeListFix
      def normalize(value)
        relocate_attached_lists(super)
      end

      private

      def relocate_attached_lists(value)
        case value
        when Array
          value.map { |item| relocate_attached_lists(item) }
        when Hash
          value = attach_list_as_nested(value)
          value.transform_values { |item| relocate_attached_lists(item) }
        else
          value
        end
      end

      def attach_list_as_nested(value)
        attached = value["attached"]
        return value unless value["model"] == "List::Item" &&
          attached.is_a?(Array)

        lists, rest = attached.partition do |item|
          item.is_a?(Hash) && item["model"].to_s.start_with?("List::")
        end
        return value if lists.empty?

        value.merge("attached" => rest,
                    "nested" => value["nested"] || lists.first)
      end
    end
  end
end

::Ceradoc::AsciiDoc::NativeLayer.singleton_class.prepend(
  Metanorma::Document::AsciiDocNativeListFix
)
