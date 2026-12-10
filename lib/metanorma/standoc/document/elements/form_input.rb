# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Elements
      # Input element for forms, associated with name/value pair to be submitted
      class FormInput < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :name, :string
        attribute :value, :string
        attribute :type, :string
        attribute :checked, :boolean
        attribute :disabled, :boolean
        attribute :readonly, :boolean
        attribute :maxlength, :integer
        attribute :minlength, :integer

        attribute :semx_id, :string
        attribute :original_id, :string

        xml do
          element "form-input"
          map_attribute "id", to: :id
          map_attribute "name", to: :name
          map_attribute "value", to: :value
          map_attribute "type", to: :type
          map_attribute "checked", to: :checked
          map_attribute "disabled", to: :disabled
          map_attribute "readonly", to: :readonly
          map_attribute "maxlength", to: :maxlength
          map_attribute "minlength", to: :minlength

          map_attribute "semx-id", to: :semx_id
          map_attribute "original-id", to: :original_id
        end
      end
    end
  end
end
