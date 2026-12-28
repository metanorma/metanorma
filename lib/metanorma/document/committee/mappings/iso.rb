# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      class Mappings
        # The ISO committee shape. The contributor whose role description is
        # "committee" carries the chain of its subdivisions — Technical
        # committee > Subcommittee > Workgroup — and the first subdivision
        # states the body's full reference ("TC 34/SC 4/WG 4"). The reference
        # is prefixed with the body the document names and looked up in the
        # iso-reference scheme, most specific unit first; a working group,
        # which the ISO feed does not publish, is reported and the reference
        # falls back to the most specific unit the register does hold.
        class Iso < Base
          SCHEME = "iso-reference"
          BODY_PREFIX = "ISO"
          JOINT_SUBTYPE = "JTC"
          JOINT_PREFIXES = ["ISO/IEC", "IEC/ISO"].freeze
          BODY_SEGMENTS = %w[ISO IEC].freeze

          class << self
            def map(contributor, date:, register:, unresolved:)
              subdivisions = subdivisions_of(contributor)
              chain = full_reference(subdivisions) || chain_of(subdivisions)
              candidates = notations_for(chain, subdivisions,
                                         body_prefix(contributor))
              resolution = first_resolution(candidates, register, date)
              unless resolution&.resolved?
                report_chain(unresolved, candidates.first, subdivisions,
                             resolution&.reason)
                return build_contributor(contributor, subdivision: subdivisions.first,
                                                      unit_ref: nil)
              end

              subdivision = subdivision_for(subdivisions, resolution.notation)
              unless candidates.first == resolution.notation
                report_chain(unresolved, candidates.first, subdivisions,
                             "the register holds the unit only up to " \
                             "#{resolution.notation}")
              end
              build_contributor(
                contributor, subdivision: subdivision,
                             unit_ref: unit_ref_for(SCHEME, resolution, date)
              )
            end

            private

            def organization_keys
              ["ISO", "International Organization for Standardization"]
            end

            # The full reference string the body states on the committee
            # subdivision, e.g. "TC 34/SC 4/WG 4"; the per-level identifiers
            # are the fallback for a document that carries no full identifier
            def full_reference(subdivisions)
              subdivisions.each do |subdivision|
                vals(subdivision, :identifier).each do |identifier|
                  return PlainText.call(identifier) if val(identifier, :type) == "full"
                end
              end
              nil
            end

            def chain_of(subdivisions)
              subdivisions.filter_map do |subdivision|
                identifier = vals(subdivision, :identifier).find do |candidate|
                  val(candidate, :type).nil?
                end
                identifier && PlainText.call(identifier)
              end.join("/")
            end

            # The notations to try, most specific first: the register's
            # canonical notation prefixes the body ("ISO/TC 34/SC 4/WG 4"),
            # and a joint committee keeps its joint prefix ("ISO/IEC").
            def notations_for(chain, subdivisions, body)
              chain = chain.to_s.strip
              return [] if chain.empty?

              prefixed = prefixed_notations(chain, subdivisions, body)
              prefixed.flat_map { |notation| prefixes_of(notation) }.uniq
            end

            def prefixed_notations(chain, subdivisions, body)
              return [chain] if BODY_SEGMENTS.include?(chain.split("/").first)

              if joint?(subdivisions, chain)
                JOINT_PREFIXES.map { |prefix| "#{prefix} #{chain}" }
              else
                ["#{body || BODY_PREFIX}/#{chain}"]
              end
            end

            def joint?(subdivisions, chain)
              val(subdivisions.first, :subtype).to_s == JOINT_SUBTYPE ||
                chain.start_with?("#{JOINT_SUBTYPE} ")
            end

            def prefixes_of(notation)
              parts = notation.split("/")
              (1..parts.length).map do |count|
                parts.first(count).join("/")
              end.reverse
            end

            def first_resolution(candidates, register, date)
              last = nil
              candidates.each do |notation|
                resolution = register.resolve(scheme: SCHEME, notation: notation,
                                              at: date)
                return resolution if resolution.resolved?

                last = resolution
              end
              last
            end

            def subdivision_for(subdivisions, notation)
              segment = notation.split("/").last
              subdivisions.find do |subdivision|
                vals(subdivision, :identifier).any? do |identifier|
                  PlainText.call(identifier).strip == segment
                end
              end || subdivisions.first
            end

            def report_chain(unresolved, notation, subdivisions, reason)
              stated = subdivisions.last
              unresolved << Unresolved.new(
                scheme: SCHEME,
                notation: notation,
                name: name_of(stated),
                type: type_of(stated),
                reason: reason || "no unit record in the register",
              )
            end

            def body_prefix(contributor)
              val(val(contributor, :organization), :abbreviation)
            end
          end
        end
      end
    end
  end
end
