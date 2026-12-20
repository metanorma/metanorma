# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Result of an identity-keyed graph merge: the merged graph plus the
      # diagnostics raised by conflicting content or validation.
      class MergeResult < Lutaml::Model::Serializable
        attribute :graph, Graph
        attribute :diagnostics, Diagnostic, collection: true,
                                            default: -> { [] }

        yaml do
          map "graph", to: :graph
          map "diagnostics", to: :diagnostics
        end

        json do
          map "graph", to: :graph
          map "diagnostics", to: :diagnostics
        end

        def valid?
          diagnostics.none?(&:error?)
        end

        def errors
          diagnostics.select(&:error?)
        end

        def error_codes
          errors.map(&:code)
        end
      end
    end
  end
end
