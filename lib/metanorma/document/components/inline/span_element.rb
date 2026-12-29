# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        # A `<span>` wraps arbitrary inline content for styling or
        # classification. It accepts the full inline vocabulary — see
        # `Inline::Vocabulary` for the rationale.
        class SpanElement < Lutaml::Model::Serializable
          include Inline::Vocabulary

          attribute :class_attr, :string
          attribute :style, :string
          attribute :custom_charset, :string
          attribute :anchor, :string

          xml do
            element "span"
            mixed_content
            map_attribute "class", to: :class_attr
            map_attribute "style", to: :style
            map_attribute "custom-charset", to: :custom_charset
            map_attribute "anchor", to: :anchor
            map_content to: :text
            Vocabulary::VocabularyXmlMapping.apply_inline_mappings(self)
          end
        end
      end
    end
  end
end
