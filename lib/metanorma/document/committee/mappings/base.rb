# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      class Mappings
        # The shared reading of a committee contributor: the organization and
        # its subdivisions, the document function the role states, and the
        # contributor the one shape is emitted as. A mapping names the
        # organizations it reads and how it turns a chain of subdivisions into
        # a unit reference.
        class Base
          extend Metanorma::Document::ModelAccess

          class << self
            # Whether +organization+ is one this mapping reads
            #
            # @param organization [Metanorma::Document::Relaton::Organization, nil]
            # @return [Boolean]
            def organization?(organization)
              keys_of(organization).any? { |key| organization_keys.include?(key) }
            end

            # Whether +subject+ is one this mapping reads: an organization
            # this mapping covers, or a committee contributor of one (a
            # contributor of an organization the mapping does not cover is
            # never read, whatever its role states)
            #
            # @param subject [Metanorma::Document::Relaton::Organization,
            #   Metanorma::Document::Relaton::ContributionInfo, nil]
            # @return [Boolean]
            def reads?(subject)
              organization?(subject) ||
                (organization?(val(subject, :organization)) &&
                  committee?(subject))
            end

            # Whether +contributor+ is a committee contributor: its role
            # states the document function the committee had
            #
            # @param contributor [Metanorma::Document::Relaton::ContributionInfo]
            # @return [Boolean]
            def committee?(contributor)
              functions_of(contributor).any? { |_, description| description == "committee" } &&
                subdivisions_of(contributor).any?
            end

            # The one shape for +contributor+
            #
            # @param contributor [Metanorma::Document::Relaton::ContributionInfo]
            # @param date [String, nil] the document date
            # @param register [Committee::Register]
            # @param unresolved [Array<Committee::Unresolved>] the report
            # @return [Metanorma::Document::Relaton::ContributionInfo]
            def map(contributor, date:, register:, unresolved:)
              raise NotImplementedError, "#{name} must implement .map"
            end

            private

            # The names and abbreviations of the organizations this mapping
            # reads, as documents state them
            def organization_keys
              []
            end

            def keys_of(organization)
              return [] unless organization

              [val(organization, :abbreviation)] +
                vals(organization, :name).map { |name| PlainText.call(name) } +
                vals(organization, :identifier).map { |identifier| val(identifier, :value) }
            end

            def functions_of(contributor)
              vals(contributor, :role).map do |role|
                [val(role, :type), PlainText.call(vals(role, :description))]
              end
            end

            def subdivisions_of(contributor)
              vals(val(contributor, :organization), :subdivision)
            end

            def name_of(subdivision)
              PlainText.call(vals(subdivision, :name))
            end

            def type_of(subdivision)
              val(subdivision, :type)
            end

            def subtype_of(subdivision)
              val(subdivision, :subtype)
            end

            # The first identifier a subdivision states, as the document
            # writes it
            def identifier_of(subdivision)
              vals(subdivision, :identifier).filter_map(&:value).first
            end

            # The abbreviation the organization of +contributor+ states
            def abbreviation_of(contributor)
              val(val(contributor, :organization), :abbreviation)
            end

            # The unit reference the subdivision carries: the scheme, the
            # notation that resolved, the register URI of the record it
            # names, and the date the unit is meant where the document
            # states one
            def unit_ref_for(scheme, resolution, date)
              return nil unless resolution&.resolved?

              ::Relaton::Org::Unit::UnitRef.new(
                scheme: scheme,
                notation: resolution.notation,
                at: date,
                ref: resolution.unit.id,
              )
            end

            # The one contributor: the document function as the role, the
            # organization's own name, abbreviation and identifiers, and one
            # subdivision carrying the unit reference (nil when the register
            # could not resolve the reference — the document's own subdivision
            # then stays as stated)
            def build_contributor(contributor, subdivision:, unit_ref:)
              roles = vals(contributor, :role).map do |role|
                Metanorma::Document::Relaton::ContributorRole.new(type: val(role, :type))
              end
              organization = val(contributor, :organization)
              Metanorma::Document::Relaton::ContributionInfo.new(
                role: roles,
                organization: Metanorma::Document::Relaton::Organization.new(
                  name: vals(organization, :name),
                  abbreviation: val(organization, :abbreviation),
                  identifier: vals(organization, :identifier),
                  uri: vals(organization, :uri),
                  subdivision: [build_subdivision(subdivision, unit_ref)],
                ),
              )
            end

            # The subdivision carries the unit reference in the org record
            # model's own shape (Relaton::Org::Unit::UnitRef); its name and
            # type stay as the document states them
            def build_subdivision(subdivision, unit_ref)
              Metanorma::Document::Relaton::OrgSubdivision.new(
                type: type_of(subdivision),
                subtype: val(subdivision, :subtype),
                name: vals(subdivision, :name),
                unit_ref: unit_ref,
              )
            end
          end
        end
      end
    end
  end
end
