# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      class Mappings
        # The IEEE committee shape (relaton/relaton#680). An IEEE standard's
        # committee contributor carries a chain of subdivisions — the
        # Society, the balloting group, the working group, the committee —
        # named in free text, and the register keys those units by the
        # acronyms of the ieee-acronym and ieee-project schemes, not by one
        # notation rule. Each subdivision's stated name is looked up through
        # the register's own query surface, in document order; the first unit
        # named becomes the reference, a subdivision no unit names is
        # reported as stated, and a subdivision whose unit the register holds
        # is not reported.
        class Ieee < Base
          SCHEMES = %w[ieee-acronym ieee-project].freeze

          class << self
            def map(contributor, date:, register:, unresolved:)
              subdivisions = subdivisions_of(contributor)
              resolution, subdivision = first_resolution(subdivisions, register)
              unless resolution&.resolved?
                subdivisions.each do |stated|
                  report(unresolved, stated,
                         resolution&.reason ||
                           "the document states no committee name")
                end
                return build_contributor(
                  contributor, subdivision: subdivisions.first, unit_ref: nil
                )
              end

              subdivisions.each do |stated|
                next if stated.equal?(subdivision)

                attempt = register.resolve_name(name_of(stated),
                                                schemes: SCHEMES)
                next if attempt.resolved?

                report(unresolved, stated, attempt.reason)
              end
              build_contributor(
                contributor, subdivision: subdivision,
                             unit_ref: unit_ref_for(resolution.scheme,
                                                    resolution, date)
              )
            end

            private

            def organization_keys
              ["IEEE", "Institute of Electrical and Electronic Engineers",
               "Institute of Electrical and Electronics Engineers"]
            end

            def first_resolution(subdivisions, register)
              last = nil
              subdivisions.each do |subdivision|
                resolution = register.resolve_name(name_of(subdivision),
                                                   schemes: SCHEMES)
                return [resolution, subdivision] if resolution.resolved?

                last = resolution
              end
              [last, nil]
            end

            def report(unresolved, subdivision, reason)
              name = name_of(subdivision)
              unresolved << Unresolved.new(
                scheme: nil, notation: name, name: name,
                type: type_of(subdivision),
                reason: reason || "no unit record in the register"
              )
            end
          end
        end
      end
    end
  end
end
