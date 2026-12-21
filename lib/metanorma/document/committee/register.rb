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
        # names no unit, or several without a date). The scheme and notation
        # are the identifier the attempt was made by.
        Resolution = Struct.new(:unit, :notation, :scheme, :reason,
                                keyword_init: true) do
          def resolved?
            !unit.nil?
          end
        end

        attr_reader :index

        # @param path [String] the register directory: one YAML file per unit
        def initialize(path)
          @index = ::Relaton::Org::Index.load(path)
          @query = ::Relaton::Org::Query.new(@index)
          @resolver = ::Relaton::Org::Resolver.new(@query)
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
          Resolution.new(unit: unit, notation: notation, scheme: scheme)
        rescue ::Relaton::Org::Resolver::Unresolved => e
          Resolution.new(notation: notation, scheme: scheme, reason: e.message)
        end

        # The unit a name the document states resolves to: the register
        # records whose names, abbreviations or identifier notations state
        # the name as a case-insensitive substring — the query surface's own
        # free-text filter — narrowed to the identifier schemes where the
        # caller names them. One unit answers with its canonical record and
        # the identifier the unit states in that scheme; none or several are
        # reported, never guessed.
        #
        # @param name [String] the name as the document states it
        # @param schemes [Array<String>, nil] the identifier schemes the
        #   unit's identifier is stated in
        # @return [Resolution]
        def resolve_name(name, schemes: nil)
          text = name.to_s.strip
          return Resolution.new(reason: "no name is stated") if text.empty?

          allowed = Array(schemes).map(&:to_s).reject(&:empty?)
          groups = named_groups(text, allowed)
          return no_unit(text) if groups.empty?
          return several_units(text, groups) if groups.length > 1

          unit = groups.first.canonical
          identifier = identifier_for(unit, allowed) || unit.identifiers.first
          Resolution.new(unit: unit, notation: identifier&.notation,
                         scheme: identifier&.scheme)
        end

        private

        def named_groups(text, allowed)
          groups = @query.search(q: text).records
            .filter_map { |record| @index.group_of(record.id) }
            .uniq(&:key)
          return groups if allowed.empty?

          groups.select { |group| identifier_for(group.canonical, allowed) }
        end

        def identifier_for(unit, schemes)
          identifiers = Array(unit.identifiers)
          return identifiers.first if schemes.empty?

          identifiers.find do |identifier|
            schemes.include?(identifier.scheme.to_s)
          end
        end

        def no_unit(text)
          Resolution.new(notation: text,
                         reason: "#{text} names no unit in the register")
        end

        def several_units(text, groups)
          Resolution.new(notation: text,
                         reason: "#{text} names several units: " \
                                 "#{groups.map(&:key).join(', ')}")
        end
      end
    end
  end
end
