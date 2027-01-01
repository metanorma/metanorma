# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  class Compile
    class Contract < ::Lutaml::Model::Serializable
      # One compile phase reported by the phase timer: its name, duration
      # in seconds, and whether it ran to completion.
      class Timing < ::Lutaml::Model::Serializable
        attribute :name, :string
        attribute :seconds, :float
        attribute :completed, :boolean, default: -> { true }

        key_value do
          map "name", to: :name
          map "seconds", to: :seconds
          map "completed", to: :completed
        end
      end
    end
  end
end
