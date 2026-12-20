# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      class Mappings
        # The GB committee shape (relaton/relaton#680). A GB standard states
        # its technical committee as a contributor whose role type is
        # technical-committee and whose organization name is the committee's
        # own name ("Food products"); the body itself the document states as
        # GB (its author and publisher contributors, and ext/gbtype/gbprefix).
        # The register holds no GB unit records yet: the committee name is
        # carried as the subdivision name exactly as stated and reported
        # unresolved, never replaced by an inferred identifier.
        class Gb < Base
          ROLE = "technical-committee"
          BODY_NAME = "GB"
          BODY_ABBREVIATION = "GB"
          SUBDIVISION_TYPE = "Technical committee"

          class << self
            # A GB committee contributor is not read by its organization:
            # the organization name the document states is the committee
            # itself
            def reads?(subject)
              committee?(subject)
            end

            def committee?(contributor)
              functions_of(contributor).any? { |type, _| type == ROLE } &&
                vals(val(contributor, :organization), :name).any?
            end

            def map(contributor, date:, register:, unresolved:)
              names = vals(val(contributor, :organization), :name)
              name = PlainText.call(names)
              resolution = register.resolve_name(name)
              unless resolution.resolved?
                unresolved << Unresolved.new(
                  scheme: nil, notation: name, name: name, type: ROLE,
                  reason: resolution.reason
                )
              end
              Metanorma::Document::Relaton::ContributionInfo.new(
                role: roles_of(contributor),
                organization: Metanorma::Document::Relaton::Organization.new(
                  name: [body_name],
                  abbreviation: BODY_ABBREVIATION,
                  subdivision: [subdivision_of(names, resolution, date)],
                ),
              )
            end

            private

            def roles_of(contributor)
              vals(contributor, :role).map do |role|
                Metanorma::Document::Relaton::ContributorRole.new(
                  type: val(role, :type),
                )
              end
            end

            def body_name
              Metanorma::Document::Relaton::LocalizedName.from_xml(
                "<name>#{BODY_NAME}</name>",
              )
            end

            def subdivision_of(names, resolution, date)
              Metanorma::Document::Relaton::OrgSubdivision.new(
                type: SUBDIVISION_TYPE, name: names,
                unit_ref: unit_ref_for(resolution.scheme, resolution, date)
              )
            end
          end
        end
      end
    end
  end
end
