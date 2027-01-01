# frozen_string_literal: true

require "lutaml/model"
require_relative "../../diagnostic"
require_relative "artifact"
require_relative "metadata"

module Metanorma
  class Compile
    class Contract < ::Lutaml::Model::Serializable
      # The typed outcome of compiling one Contract. Every requested
      # artifact is returned in memory; diagnostics are the typed
      # Metanorma::Diagnostic records; errors is the human-readable
      # failure list; metadata carries provenance and phase timings.
      class Result < ::Lutaml::Model::Serializable
        STATUS_OK = "ok"
        STATUS_PARTIAL = "partial"
        STATUS_FAILED = "failed"
        STATUSES = [STATUS_OK, STATUS_PARTIAL, STATUS_FAILED].freeze

        attribute :status, :string, values: STATUSES,
                                    default: -> { STATUS_FAILED }
        attribute :artifacts, Artifact, collection: true, default: -> { [] }
        attribute :diagnostics, Metanorma::Diagnostic, collection: true,
                                                       default: -> { [] }
        attribute :errors, :string, collection: true, default: -> { [] }
        attribute :metadata, Metadata

        key_value do
          map "status", to: :status
          map "artifacts", to: :artifacts, render_empty: true
          map "diagnostics", to: :diagnostics, render_empty: true
          map "errors", to: :errors, render_empty: true
          map "metadata", to: :metadata
        end

        def ok?
          status == STATUS_OK
        end

        alias success? ok?

        def partial?
          status == STATUS_PARTIAL
        end

        def failed?
          status == STATUS_FAILED
        end

        def error_diagnostics
          diagnostics.select { |d| d.policy == "error" }
        end

        def warnings
          diagnostics.select { |d| d.policy == "warning" }
        end

        # The artifact for +format+ (String or Symbol), or nil.
        def artifact(format)
          wanted = format.to_s
          artifacts.find { |a| a.format == wanted }
        end

        def [](format)
          artifact(format)
        end

        def artifact_names
          artifacts.map(&:name)
        end

        def timings
          metadata&.timings || []
        end
      end
    end
  end
end
