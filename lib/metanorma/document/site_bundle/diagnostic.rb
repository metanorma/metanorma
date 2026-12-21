# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # Structured diagnostic emitted by compatibility checks.
      class Diagnostic < Lutaml::Model::Serializable
        attribute :severity, :string, default: -> { "error" }
        attribute :code, :string
        attribute :field, :string
        attribute :message, :string
        attribute :expected, :string
        attribute :actual, :string

        key_value do
          map "severity", to: :severity
          map "code", to: :code
          map "field", to: :field
          map "message", to: :message
          map "expected", to: :expected, render_nil: false
          map "actual", to: :actual, render_nil: false
        end

        def error?
          severity == "error"
        end
      end
    end
  end
end
