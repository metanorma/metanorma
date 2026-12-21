# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Elements
      # Label associated with form input element. The text and inline markup
      # of the label come from the document-layer model.
      class Label < Metanorma::Document::Elements::Label
        attribute :semx_id, :string
        attribute :original_id, :string

        xml do
          map_attribute "semx-id", to: :semx_id
          map_attribute "original-id", to: :original_id
        end
      end
    end
  end
end
