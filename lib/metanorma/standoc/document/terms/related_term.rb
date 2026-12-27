# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Terms
      # Term related to the current term.
      class RelatedTerm < Lutaml::Model::Serializable
        attribute :type, :string
        attribute :preferred, Metanorma::Standoc::Document::Terms::Designation
        attribute :xref, Metanorma::Document::Components::Inline::XrefElement
        attribute :eref, Metanorma::Document::Components::Inline::ErefElement
        attribute :termref, Metanorma::Document::Components::Inline::TermrefElement
        attribute :errormsg, Metanorma::Document::Components::Inline::ErrorMessage

        attribute :semx_id, :string
        attribute :original_id, :string

        xml do
          element "related"
          ordered
          map_attribute "type", to: :type
          map_element "preferred", to: :preferred
          map_element "xref", to: :xref
          map_element "eref", to: :eref
          map_element "termref", to: :termref
          map_element "errormsg", to: :errormsg

          map_attribute "semx-id", to: :semx_id
          map_attribute "original-id", to: :original_id
        end
      end
    end
  end
end
