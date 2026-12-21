# frozen_string_literal: true

module Metanorma
  module Document
    class RenderingContract
      # An inline leaf node in the mirror wire format.
      class InlineSpec < Lutaml::Model::Serializable
        attribute :node_type, :string
        attribute :description, :string
        attribute :attrs, :string, collection: true, default: -> { [] }
        attribute :ruby_class, :string

        key_value do
          map "node_type", to: :node_type
          map "description", to: :description, render_nil: false
          map "attrs", to: :attrs
          map "ruby_class", to: :ruby_class, render_nil: false
        end
      end
    end
  end
end
