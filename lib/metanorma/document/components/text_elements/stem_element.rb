# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module TextElements
        # Mathematically formatted text.
        class StemElement < TextElement
          # The MathML model (mml/v3) is loaded only when a stem is actually
          # constructed or mapped: HTML renderers register the class at load
          # time, and every document without stems should not pay for mml.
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

          attribute :id, :string
          attribute :stem_type, :string
          attribute :block_attr, :string
          attribute :number_format, :string
          attribute :math, "Mml::V3::Math"
          attribute :asciimath, Asciiml
          attribute :latexmath, LatexmathElement

          xml do
            element "stem"
            ordered
            map_attribute "id", to: :id
            map_attribute "type", to: :stem_type
            map_attribute "block", to: :block_attr
            map_attribute "number-format", to: :number_format
            map_element "math", to: :math
            map_element "asciimath", to: :asciimath
            map_element "latexmath", to: :latexmath
          end
        end
      end
    end
  end
end
