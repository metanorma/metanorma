# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Typed collection of diagnostics returned by model validation.
      class ValidationResult < Lutaml::Model::Serializable
        attribute :diagnostics, Diagnostic, collection: true,
                                            default: -> { [] }

        yaml do
          map "diagnostics", to: :diagnostics
        end

        json do
          map "diagnostics", to: :diagnostics
        end

        def valid?
          diagnostics.none?(&:error?)
        end

        def errors
          diagnostics.select(&:error?)
        end

        def warnings
          diagnostics.select(&:warning?)
        end

        def codes
          diagnostics.map(&:code)
        end

        def error_codes
          errors.map(&:code)
        end

        def <<(diagnostic)
          diagnostics << diagnostic
          self
        end
      end
    end
  end
end
