# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      # The per-publisher mappings of a flavour's committee shape to the one
      # shape. A flavour registers one mapping; the transformer resolves a
      # committee contributor to the mapping that reads it.
      #
      #   Mappings.resolve(contributor)
      #   # => Mappings::Iso, Mappings::Iho, Mappings::Itu, Mappings::Ietf,
      #   #    Mappings::Ieee, Mappings::Gb, or nil when the document states a
      #   #    contributor no mapping covers
      class Mappings
        autoload :Base, "metanorma/document/committee/mappings/base"
        autoload :Iso, "metanorma/document/committee/mappings/iso"
        autoload :Iho, "metanorma/document/committee/mappings/iho"
        autoload :Itu, "metanorma/document/committee/mappings/itu"
        autoload :Ietf, "metanorma/document/committee/mappings/ietf"
        autoload :Ieee, "metanorma/document/committee/mappings/ieee"
        autoload :Gb, "metanorma/document/committee/mappings/gb"

        class << self
          # Registers +mapping+ for the organizations it reads; idempotent
          #
          # @param mapping [Class<Mappings::Base>]
          # @return [Class<Mappings::Base>]
          def register(mapping)
            registered << mapping unless registered.include?(mapping)
            mapping
          end

          # The mapping that reads +subject+: a committee contributor, or the
          # organization of one
          #
          # @param subject [Metanorma::Document::Relaton::ContributionInfo,
          #   Metanorma::Document::Relaton::Organization, nil]
          # @return [Class<Mappings::Base>, nil]
          def resolve(subject)
            registered.find { |mapping| mapping.reads?(subject) }
          end

          # Every registered mapping, in registration order
          #
          # @return [Array<Class<Mappings::Base>>]
          def registered
            @registered ||= []
          end
        end
      end

      Mappings.register(Mappings::Iso)
      Mappings.register(Mappings::Iho)
      Mappings.register(Mappings::Itu)
      Mappings.register(Mappings::Ietf)
      Mappings.register(Mappings::Ieee)
      Mappings.register(Mappings::Gb)
    end
  end
end
