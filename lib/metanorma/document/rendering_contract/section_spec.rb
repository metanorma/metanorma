# frozen_string_literal: true

module Metanorma
  module Document
    class RenderingContract
      # A rendered section node in the mirror wire format, carrying the
      # heading and label metadata the SPA and HTML renderers share.
      class SectionSpec < Lutaml::Model::Serializable
        attribute :node_type, :string
        attribute :html_tag, :string, default: -> { "section" }
        attribute :heading_tag, :string
        attribute :heading_class, :string
        attribute :badge_class, :string, default: -> { "badge-neutral" }
        attribute :label, :string, default: -> { "" }
        attribute :attrs, :string, collection: true, default: -> { [] }
        attribute :slots, :string, collection: true, default: -> { [] }
        attribute :ruby_handler, :string
        attribute :no_anchor, :boolean, default: -> { false }
        attribute :no_numbering, :boolean, default: -> { false }

        key_value do
          map "node_type", to: :node_type
          map "html_tag", to: :html_tag
          map "heading_tag", to: :heading_tag
          map "heading_class", to: :heading_class
          map "badge_class", to: :badge_class
          map "label", to: :label
          map "attrs", to: :attrs
          map "slots", to: :slots
          map "ruby_handler", to: :ruby_handler, render_nil: false
          map "no_anchor", to: :no_anchor
          map "no_numbering", to: :no_numbering
        end
      end
    end
  end
end
