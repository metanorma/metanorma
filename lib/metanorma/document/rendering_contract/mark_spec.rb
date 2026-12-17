# frozen_string_literal: true

module Metanorma
  module Document
    class RenderingContract
      # A text mark carried by a mirror text node.
      class MarkSpec < Lutaml::Model::Serializable
        attribute :node_type, :string
        attribute :html_tag, :string
        attribute :css_class, :string
        attribute :attrs, :string, collection: true, default: -> { [] }
        attribute :ruby_element, :string

        key_value do
          map "node_type", to: :node_type
          map "html_tag", to: :html_tag
          map "css_class", to: :css_class, render_nil: false
          map "attrs", to: :attrs
          map "ruby_element", to: :ruby_element, render_nil: false
        end
      end
    end
  end
end
