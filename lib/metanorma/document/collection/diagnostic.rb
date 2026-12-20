# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # A typed validation or layout finding. Diagnostics are output
      # alongside models rather than being logged and dropped.
      class Diagnostic < Lutaml::Model::Serializable
        include HashDefaults

        SEVERITIES = %w[error warning info].freeze

        attribute :code, :string
        attribute :severity, :string, default: "error"
        attribute :message, :string
        attribute :subject, :string
        hash_attribute :details

        yaml do
          map "code", to: :code
          map "severity", to: :severity
          map "message", to: :message
          map "subject", to: :subject
          map "details", to: :details
        end

        json do
          map "code", to: :code
          map "severity", to: :severity
          map "message", to: :message
          map "subject", to: :subject
          map "details", to: :details
        end

        def error?
          severity.to_s == "error"
        end

        def warning?
          severity.to_s == "warning"
        end
      end
    end
  end
end
