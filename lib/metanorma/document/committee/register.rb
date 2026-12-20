# frozen_string_literal: true

require "relaton"

module Metanorma
  module Document
    module Committee
      # The unit register a committee reference resolves through. The
      # resolution is relaton's own Relaton::Org::Resolver (part 6 of the
      # org-units cut): a scheme-qualified lookup through the query surface
      # over relaton/org-units-data, and a dated reference answered by the
      # record current at the date. This class holds no register layout of
      # its own.
      #
      #   register = Metanorma::Document::Committee::Register.new("register")
      #   register.resolve(scheme: "iso-reference", notation: "ISO/TC 1",
      #                    at: "2016-05-01").unit.id
      #   # => "https://relaton.org/units/iso/45432"
      class Register
        # One attempt: the unit record when the register resolves to it, and
        # the reason the resolver raises when it does not (a reference that
        # names no unit, or several without a date).
        Resolution = Struct.new(:unit, :notation, :reason, keyword_init: true) do
          def resolved?
            !unit.nil?
          end
        end

        attr_reader :index

        # @param path [String] the register directory: one YAML file per unit
        def initialize(path)
          @index = ::Relaton::Org::Index.load(path)
          @resolver = ::Relaton::Org::Resolver.new(
            ::Relaton::Org::Query.new(@index),
          )
        end

        # The unit an identifier names, as it was at +at+
        #
        # @param scheme [String] the identifier scheme (iso-reference,
        #   iho-abbreviation, ...)
        # @param notation [String] the notation as the body states it
        # @param at [String, nil] the date the unit is meant at
        # @return [Resolution]
        def resolve(scheme:, notation:, at: nil)
          reference = ::Relaton::Org::Unit::UnitRef.new(
            scheme: scheme, notation: notation, at: at,
          )
          unit = @resolver.resolve(reference)
          Resolution.new(unit: unit, notation: notation)
        rescue ::Relaton::Org::Resolver::Unresolved => e
          Resolution.new(reason: e.message)
        end
      end
    end
  end
end
