# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      class Mappings
        # The ITU committee shape (relaton/relaton#680). A recommendation's
        # committee contributor names the sector by its Bureau ("T" or "R")
        # and the study group as a Group subdivision ("Study Group 17",
        # identifier "SG17"). The register spells a study group's notation
        # per sector — "SG17" under itu-t-sg and "SG 1" under itu-r-sg — and
        # holds the Telecommunication Standardization Advisory Group as
        # TSAG. Where the contributor carries no Bureau the organization's
        # own abbreviation (ITU-T / ITU-R) or the group name names the
        # sector.
        class Itu < Base
          SECTORS = { "T" => "t", "R" => "r" }.freeze
          SCHEMES = { "t" => "itu-t-sg", "r" => "itu-r-sg" }.freeze
          STUDY_GROUP = /Study Group\s*(\d+)/i
          STUDY_GROUP_IDENTIFIER = /\ASG\s*(\d+)\z/i
          TSAG = /TSAG|Telecommunication Standardization Advisory Group/i

          class << self
            def map(contributor, date:, register:, unresolved:)
              subdivisions = subdivisions_of(contributor)
              group = group_of(subdivisions) || subdivisions.last
              sector = sector_of(contributor, group)
              scheme, notation = reference_for(group, sector)
              resolution = resolve_reference(register, scheme, notation, date)
              unless resolution&.resolved?
                unresolved << Unresolved.new(
                  scheme: scheme, notation: notation || name_of(group),
                  name: name_of(group), type: type_of(group),
                  reason: resolution&.reason ||
                    "the document states no study group notation"
                )
                return build_contributor(contributor, subdivision: group,
                                                      unit_ref: nil)
              end

              build_contributor(
                contributor, subdivision: group,
                             unit_ref: unit_ref_for(scheme, resolution, date)
              )
            end

            private

            def organization_keys
              ["ITU", "ITU-T", "ITU-R", "International Telecommunication Union"]
            end

            # The subdivision that names the group the document is from:
            # the Group subdivision, by its subtype or type, or one whose
            # name states a study group or the advisory group
            def group_of(subdivisions)
              subdivisions.find do |subdivision|
                subtype_of(subdivision).to_s.casecmp?("study-group") ||
                  type_of(subdivision).to_s.casecmp?("group") ||
                  study_group_number(subdivision) ||
                  tsag?(subdivision)
              end
            end

            # The sector letter the document states: the Bureau's name,
            # else the organization's abbreviation (ITU-T / ITU-R), else the
            # group name's own prefix
            def sector_of(contributor, group)
              bureau = subdivisions_of(contributor).find do |subdivision|
                type_of(subdivision).to_s.casecmp?("bureau")
              end
              letter = name_of(bureau).to_s.strip.upcase[0]
              unless SECTORS.key?(letter)
                letter = abbreviation_of(contributor).to_s[/ITU-([TR])/i, 1]&.upcase
              end
              unless SECTORS.key?(letter)
                letter = name_of(group).to_s[/ITU-([TR])/i, 1]&.upcase
              end
              SECTORS[letter]
            end

            # The scheme and notation the register spells the group's
            # notation in; nil when the document states no group the register
            # could name
            def reference_for(group, sector)
              return [nil, nil] unless group

              if (number = study_group_number(group))
                return [nil, nil] unless sector

                scheme = SCHEMES[sector]
                notation = sector == "r" ? "SG #{number.to_i}" : "SG#{number.to_i}"
                return [scheme, notation]
              end
              return [nil, "TSAG"] if tsag?(group)

              [nil, nil]
            end

            def study_group_number(subdivision)
              match = STUDY_GROUP.match(name_of(subdivision).to_s) ||
                STUDY_GROUP_IDENTIFIER.match(identifier_of(subdivision).to_s)
              match && match[1]
            end

            def tsag?(subdivision)
              TSAG.match?(name_of(subdivision).to_s) ||
                TSAG.match?(identifier_of(subdivision).to_s)
            end

            # A scheme-qualified reference resolves through the resolver; the
            # advisory group, which the register states by a scheme-less
            # notation, is answered by the register's name lookup
            def resolve_reference(register, scheme, notation, date)
              return nil if notation.nil?

              attempt = register.resolve(scheme: scheme, notation: notation, at: date)
              return attempt if attempt.resolved? || scheme

              register.resolve_name(notation)
            end
          end
        end
      end
    end
  end
end
