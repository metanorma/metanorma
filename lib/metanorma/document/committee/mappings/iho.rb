# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      class Mappings
        # The IHO committee shape. The contributor whose role description is
        # "committee" carries its Committee and Workgroup as sibling
        # subdivisions, named by the body's codes ("hssc", "tsmad"). The
        # codes are upper-cased and looked up in the iho-abbreviation scheme;
        # the first subdivision the register resolves becomes the reference,
        # and a code the register does not hold (a retired code such as
        # tsmad) is reported as the document states it.
        class Iho < Base
          SCHEME = "iho-abbreviation"

          class << self
            def map(contributor, date:, register:, unresolved:)
              subdivisions = subdivisions_of(contributor)
              resolution, subdivision = first_resolution(subdivisions, register, date)
              unless resolution&.resolved?
                subdivisions.each do |stated|
                  report(unresolved, stated,
                         resolution&.reason || "the document states no notation")
                end
                return build_contributor(contributor, subdivision: subdivisions.first,
                                                      unit_ref: nil)
              end

              subdivisions.each do |stated|
                next if stated.equal?(subdivision)

                attempt = resolution_of(stated, register, date)
                next if attempt&.resolved?

                report(unresolved, stated,
                       attempt&.reason || "the document states no notation")
              end
              build_contributor(
                contributor, subdivision: subdivision,
                             unit_ref: unit_ref_for(SCHEME, resolution, date)
              )
            end

            private

            def organization_keys
              ["IHO", "International Hydrographic Organization"]
            end

            def first_resolution(subdivisions, register, date)
              subdivisions.each do |subdivision|
                resolution = resolution_of(subdivision, register, date)
                return [resolution, subdivision] if resolution&.resolved?
              end
              [nil, nil]
            end

            def resolution_of(subdivision, register, date)
              notation = notation_of(subdivision)
              return nil if notation.empty?

              register.resolve(scheme: SCHEME, notation: notation, at: date)
            end

            # The body names its units by abbreviation; the register keeps the
            # code upper-cased
            def notation_of(subdivision)
              PlainText.call(vals(subdivision, :name)).to_s.upcase
            end

            def report(unresolved, subdivision, reason)
              unresolved << Unresolved.new(
                scheme: SCHEME,
                notation: notation_of(subdivision),
                name: name_of(subdivision),
                type: type_of(subdivision),
                reason: reason,
              )
            end
          end
        end
      end
    end
  end
end
