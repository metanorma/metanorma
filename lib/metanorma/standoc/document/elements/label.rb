# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Elements
      # Label associated with form input element
      class Label < Metanorma::Document::Components::ReferenceElements::ReferenceToIdElement
        # Identifier of the form input element this label belongs to
        attribute :for_attr, :string
        attribute :semx_id, :string
        attribute :original_id, :string
        xml do
          element "label"

          map_attribute "for", to: :for_attr
          map_attribute "semx-id", to: :semx_id
          map_attribute "original-id", to: :original_id
        end
      end
    end
  end
end
