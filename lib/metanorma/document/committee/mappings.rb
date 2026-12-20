# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      # The per-publisher mappings of a flavour's committee shape to the one
      # shape. A flavour registers one mapping; the transformer resolves a
      # committee contributor's organization to the mapping that reads it.
      #
      #   Mappings.resolve(contributor.organization)
      #   # => Mappings::Iso, Mappings::Iho, or nil when the document states
      #   #    an organization no mapping covers
      class Mappings
        autoload :Base, "metanorma/document/committee/mappings/base"
        autoload :Iso, "metanorma/document/committee/mappings/iso"
        autoload :Iho, "metanorma/document/committee/mappings/iho"

        class << self
          # Registers +mapping+ for the organizations it reads; idempotent
          #
          # @param mapping [Class<Mappings::Base>]
          # @return [Class<Mappings::Base>]
          def register(mapping)
            registered << mapping unless registered.include?(mapping)
            mapping
          end

          # The mapping that reads +organization+
          #
          # @param organization [Metanorma::Document::Relaton::Organization, nil]
          # @return [Class<Mappings::Base>, nil]
          def resolve(organization)
            registered.find { |mapping| mapping.organization?(organization) }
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
    end
  end
end
