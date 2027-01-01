# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Metadata
      module Unitsml
        # Unit symbol. type="HTML" symbols can carry inline markup
        # (e.g. "nmol mol <sup>−1</sup>"), type="MathMl" symbols carry a
        # MathML <math> child, so this is a mixed-content model.
        class UnitSymbol < Lutaml::Model::Serializable
          # mml/v3 is loaded only when a UnitSymbol is actually mapped or
          # constructed; loading it from this file at require time pulled the
          # full MathML model tree into every compile that references the
          # UnitsML extension model.
          def self.ensure_mml_loaded
            require "mml"
            require "mml/v3"
          end

          def self.mappings_for(*args, **kwargs)
            ensure_mml_loaded
            super
          end

          def self.from_xml(*args, **kwargs)
            ensure_mml_loaded
            super
          end

          def self.from_hash(*args, **kwargs)
            ensure_mml_loaded
            super
          end

          def initialize(*args, **kwargs)
            self.class.ensure_mml_loaded
            super
          end

          attribute :type, :string
          attribute :text, :string, collection: true
          attribute :sup, Metanorma::Document::Components::Inline::SupElement,
                    collection: true
          attribute :sub, Metanorma::Document::Components::Inline::SubElement,
                    collection: true
          attribute :math, "Mml::V3::Math", collection: true

          xml do
            element "UnitSymbol"
            namespace Unitsml::Namespace
            mixed_content
            map_attribute "type", to: :type
            map_content to: :text
            map_element "sup", to: :sup
            map_element "sub", to: :sub
            map_element "math", to: :math
          end
        end
      end
    end
  end
end
