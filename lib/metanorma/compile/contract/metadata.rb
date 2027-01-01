# frozen_string_literal: true

require "lutaml/model"
require_relative "timing"

module Metanorma
  class Compile
    class Contract < ::Lutaml::Model::Serializable
      # Provenance of one contract compile: the request identity, the
      # resolved flavor, the tool version and the phase timings. Paths are
      # as requested; no temporary directory path is exposed because the
      # temporary root is always removed before the Result is returned.
      class Metadata < ::Lutaml::Model::Serializable
        attribute :document, :string
        attribute :source_name, :string
        attribute :source_digest, :string
        attribute :requested_flavor, :string
        attribute :flavor, :string
        attribute :frontend, :string
        attribute :outputs, :string, collection: true, default: -> { [] }
        attribute :validation_enabled, :boolean, default: -> { true }
        attribute :profile, :boolean, default: -> { false }
        attribute :metanorma_version, :string
        attribute :duration_seconds, :float
        attribute :timings, Timing, collection: true, default: -> { [] }

        key_value do
          map "document", to: :document
          map "source_name", to: :source_name
          map "source_digest", to: :source_digest
          map "requested_flavor", to: :requested_flavor
          map "flavor", to: :flavor
          map "frontend", to: :frontend
          map "outputs", to: :outputs, render_empty: true
          map "validation_enabled", to: :validation_enabled
          map "profile", to: :profile
          map "metanorma_version", to: :metanorma_version
          map "duration_seconds", to: :duration_seconds
          map "timings", to: :timings, render_empty: true
        end
      end
    end
  end
end
