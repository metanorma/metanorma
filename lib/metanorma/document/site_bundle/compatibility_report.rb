# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # Result of checking a bundle's versions against runtime support.
      class CompatibilityReport < Lutaml::Model::Serializable
        attribute :compatible, :boolean, default: -> { true }
        attribute :diagnostics, Diagnostic, collection: true,
                                            default: -> { [] }

        key_value do
          map "compatible", to: :compatible
          map "diagnostics", to: :diagnostics, render_empty: true
        end

        def compatible?
          compatible
        end
      end
    end
  end
end
