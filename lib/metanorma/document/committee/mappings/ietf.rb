# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      class Mappings
        # The IETF committee shape (relaton/relaton#680). An RFC's committee
        # contributor carries its working group as a Workgroup subdivision,
        # identified by its acronym where the document states one
        # ("QUIC" / identifier "quic") and by its full name otherwise
        # ("CoRE Working Group"); the register keys a working group by its
        # acronym in the acronym scheme, lower-cased. The stated identifier
        # is tried first, then the acronym derived from the name with the
        # group kind suffix stripped.
        class Ietf < Base
          SCHEME = "acronym"
          # The group kind suffixes a working group's name ends with, as the
          # name lower-cases; a linear tail match, never a backtracking regex.
          SUFFIXES = ["working group", "research group", "wg", "rg"].freeze

          class << self
            def map(contributor, date:, register:, unresolved:)
              subdivisions = subdivisions_of(contributor)
              subdivision = workgroup_of(subdivisions) || subdivisions.first
              candidates = notations_for(subdivision)
              resolution = first_resolution(candidates, register)
              unless resolution&.resolved?
                unresolved << Unresolved.new(
                  scheme: SCHEME,
                  notation: candidates.first || name_of(subdivision),
                  name: name_of(subdivision), type: type_of(subdivision),
                  reason: resolution&.reason ||
                    "the document states no workgroup notation"
                )
                return build_contributor(contributor, subdivision: subdivision,
                                                      unit_ref: nil)
              end

              build_contributor(
                contributor, subdivision: subdivision,
                             unit_ref: unit_ref_for(SCHEME, resolution, date)
              )
            end

            private

            def organization_keys
              ["IETF", "Internet Engineering Task Force"]
            end

            def workgroup_of(subdivisions)
              subdivisions.find do |subdivision|
                type_of(subdivision).to_s.casecmp?("workgroup")
              end || subdivisions.first
            end

            # The notations to try, in order: the identifier the subdivision
            # states, then the acronym the name states with the group kind
            # suffix stripped
            def notations_for(subdivision)
              stated = vals(subdivision, :identifier).map do |identifier|
                PlainText.call(identifier).strip.downcase
              end
              (stated + [acronym_of(name_of(subdivision))]).reject(&:empty?).uniq
            end

            def acronym_of(name)
              text = name.to_s.strip.downcase
              suffix = SUFFIXES.find { |s| text.end_with?(" #{s}") }
              text = text[0, text.length - suffix.length - 1] if suffix
              text.split.join("-")
            end

            def first_resolution(candidates, register)
              last = nil
              candidates.each do |notation|
                resolution = register.resolve(scheme: SCHEME, notation: notation)
                return resolution if resolution.resolved?

                last = resolution
              end
              last
            end
          end
        end
      end
    end
  end
end
