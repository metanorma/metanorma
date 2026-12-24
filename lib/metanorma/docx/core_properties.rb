# frozen_string_literal: true

module Metanorma
  module Docx
    # Document title (docProps/core.xml) and the title paragraph that
    # opens the body, both from the bibdata of the document model.
    #
    # The title is the bibdata title of type "main", else the first
    # title. Flavors with a cover page of their own (ISO) draw it from
    # their adapter instead.
    class CoreProperties
      include ModelUtils

      def initialize(model)
        @bibdata = attribute_value(model, :bibdata)
      end

      # The document title as plain text, or nil.
      def title
        node = main_title
        text = node && collect_all_text(node).strip
        text unless text.nil? || text.empty?
      end

      # Write the title into the core properties of +document+ (a
      # DocumentRoot).
      def apply(document)
        value = title
        document.core_properties.title = value if value
        document
      end

      private

      def main_title
        titles = attribute_collection(@bibdata, :title)
        titles.find { |t| t.type == "main" } || titles.first
      end
    end
  end
end
