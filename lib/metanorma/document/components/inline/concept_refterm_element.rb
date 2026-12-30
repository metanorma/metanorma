# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        # The refterm of a concept: the referenced term name, carrying the
        # review bookmarks the legacy cleanup places before its text.
        class ConceptReftermElement < Lutaml::Model::Serializable
          attribute :text, :string, collection: true
          attribute :bookmark, Metanorma::Document::Components::IdElements::Bookmark,
                    collection: true

          xml do
            element "refterm"
            mixed_content
            map_content to: :text
            map_element "bookmark", to: :bookmark
          end
        end
      end
    end
  end
end
