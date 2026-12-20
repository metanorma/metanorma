# frozen_string_literal: true

module Metanorma
  module Document
    class RenderingContract
      # A named region that a node exposes to the renderer.
      class SlotSpec < Lutaml::Model::Serializable
        attribute :name, :string
        attribute :kind, :string
        attribute :description, :string

        key_value do
          map "name", to: :name
          map "kind", to: :kind
          map "description", to: :description, render_nil: false
        end
      end
    end
  end
end
