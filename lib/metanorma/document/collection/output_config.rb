# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Output declaration: artifact kind, selected view and layout references,
      # profile reference, destination and typed options.
      class OutputConfig < Lutaml::Model::Serializable
        include HashDefaults

        attribute :name, :string
        attribute :kind, :string
        attribute :view, :string
        attribute :layout, :string
        attribute :profile, :string
        attribute :destination, :string
        hash_attribute :options

        yaml do
          map "name", to: :name
          map "kind", to: :kind
          map "view", to: :view
          map "layout", to: :layout
          map "profile", to: :profile
          map "destination", to: :destination
          map "options", to: :options
        end

        json do
          map "name", to: :name
          map "kind", to: :kind
          map "view", to: :view
          map "layout", to: :layout
          map "profile", to: :profile
          map "destination", to: :destination
          map "options", to: :options
        end
      end
    end
  end
end
