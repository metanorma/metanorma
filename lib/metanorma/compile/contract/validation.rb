# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  class Compile
    class Contract < ::Lutaml::Model::Serializable
      # Validation requirement of a contract. Enabled by default: the
      # flavor's semantic validation runs and its error-policy diagnostics
      # are surfaced in the Result (never a process exit).
      class Validation < ::Lutaml::Model::Serializable
        attribute :enabled, :boolean, default: -> { true }

        key_value do
          map "enabled", to: :enabled
        end
      end
    end
  end
end
