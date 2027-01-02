# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  module Document
    # Capability probes for the optional LutaML plan-lane hydration fixes.
    #
    # A mapping class declaring `model DataClass` (Relaton's Bibdata /
    # ItemData shape) must keep hydration interpretive until LutaML's
    # declared-model plan gate (#2170). Older plan walks hydrate the
    # declaring mapping class instead of the declared data class, which
    # loses the delegated model's API. Presentation model additions that
    # make a previously-unmodeled document walkable rely on that gate, so
    # they are applied only when it is present.
    class PlanSupport
      class ProbeData < ::Lutaml::Model::Serializable
      end

      class ProbeModel < ::Lutaml::Model::Serializable
        model ProbeData
        attribute :value, :string

        xml do
          element "probe"
          map_element "value", to: :value
        end
      end

      class << self
        def declared_model_hydration?
          return @declared_model_hydration if
            defined?(@declared_model_hydration)

          @declared_model_hydration = probe_declared_model_hydration
        end

        private

        def probe_declared_model_hydration
          require "lutaml/xml/leptris"
          plan = Lutaml::Xml::Leptris::PlanCompiler.compile(
            ProbeModel, Lutaml::Model::Config.default_register
          )
          !!(plan && plan[:declared_model])
        rescue StandardError, LoadError
          false
        end
      end
    end
  end
end
