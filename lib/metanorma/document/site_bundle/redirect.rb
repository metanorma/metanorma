# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # A route redirect emitted by the SPA router or static host config.
      class Redirect < Lutaml::Model::Serializable
        attribute :from, :string
        attribute :to, :string
        attribute :status, :integer, default: -> { 301 }
        attribute :reason, :string

        key_value do
          map "from", to: :from
          map "to", to: :to
          map "status", to: :status
          map "reason", to: :reason, render_nil: false
        end
      end
    end
  end
end
