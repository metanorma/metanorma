# frozen_string_literal: true

require "relaton"

module Metanorma
  module Document
    module Relaton
      # A subdivision of an organization (e.g. committee, subcommittee, workgroup).
      # Keeps its own mapping: relaton-bib 2.2.0.pre.alpha.1 Subdivision lacks
      # identifier/@id and fmt-identifier, both carried by fixtures.
      #
      # The reference to a unit record is the org record model's own
      # Relaton::Org::Unit::UnitRef (relaton/relaton#680): the identifier
      # scheme, the notation, the register URI where the unit has one, and
      # the date the unit is meant where the reference is dated. A document
      # and the register therefore state one shape.
      class OrgSubdivision < Lutaml::Model::Serializable
        attribute :type, :string
        attribute :subtype, :string
        attribute :name, LocalizedName, collection: true
        attribute :identifier, OrgSubdivisionIdentifier, collection: true
        attribute :fmt_identifier, Metanorma::Document::Components::Inline::FmtIdentifierElement,
                  collection: true
        attribute :unit_ref, ::Relaton::Org::Unit::UnitRef
        attribute :logo, LogoElement

        xml do
          element "subdivision"
          map_attribute "type", to: :type
          map_attribute "subtype", to: :subtype, render_empty: true
          map_element "name", to: :name
          map_element "identifier", to: :identifier
          map_element "fmt-identifier", to: :fmt_identifier
          map_element "unitRef", to: :unit_ref
          map_element "logo", to: :logo
        end
      end
    end
  end
end
