# frozen_string_literal: true

module Metanorma
  module Document
    # Common, typed node attributes carried by the rendering contract.
    class RenderingContract
      class AttrSpec < Lutaml::Model::Serializable
        attribute :name, :string
        attribute :type, :string, default: -> { "string" }
        attribute :description, :string

        key_value do
          map "name", to: :name
          map "type", to: :type
          map "description", to: :description, render_nil: false
        end
      end
    end
  end
end
