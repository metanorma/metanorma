# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Blocks
        # Presentation-layer rendering of a requirement: the fully
        # formatted block content emitted alongside the semantic requirement.
        class FmtProvision < RequirementDescription
          attribute :division, ProvisionDivision, collection: true

          xml do
            element "fmt-provision"
            ordered
            map_element "p", to: :p
            map_element "ul", to: :ul
            map_element "ol", to: :ol
            map_element "sourcecode", to: :sourcecode
            map_element "table", to: :table
            map_element "example", to: :example
            map_element "note", to: :note
            map_element "figure", to: :figure
            map_element "div", to: :division
          end
        end
      end
    end
  end
end
