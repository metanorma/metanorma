# frozen_string_literal: true

module Metanorma
  module Document
    class RenderingContract
      # A rendered block node in the mirror wire format.
      class BlockSpec < Lutaml::Model::Serializable
        attribute :node_type, :string
        attribute :css_class, :string
        attribute :attrs, :string, collection: true, default: -> { [] }
        attribute :children, :string, default: -> { "none" }
        attribute :slots, :string, collection: true, default: -> { [] }
        attribute :ruby_handler, :string

        key_value do
          map "node_type", to: :node_type
          map "css_class", to: :css_class
          map "attrs", to: :attrs
          map "children", to: :children
          map "slots", to: :slots
          map "ruby_handler", to: :ruby_handler, render_nil: false
        end
      end
    end
  end
end
