# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module BibData
        # Presentation XML adds localised copies of edition. Every copy is
        # read into edition_variants, which also writes them back, and
        # edition is the unlocalised one (no or empty language, preferably
        # not numberonly), else the first, whatever the element order.
        # A plain mapping, as custom from/to methods make lutaml drop the
        # element when bibdata is written as part of its document.
        module UnlocalisedEdition
          def edition
            unlocalised_edition(Array(@edition_variants)) || super
          end

          # An edition set in code replaces the copies read, and nil clears
          # them.
          def edition=(value)
            super
            return if @edition &&
              Array(@edition_variants).any? { |e| e.equal?(@edition) }

            self.edition_variants = @edition && [@edition]
          end

          # An edition given to new, or alone in JSON, sets no
          # edition_variants.
          def edition_variants
            read = super
            Array(read).empty? && edition ? [edition] : read
          end

          def edition_variants=(editions)
            super
            chosen = unlocalised_edition(Array(@edition_variants))
            self.edition = chosen if chosen
          end

          private

          def unlocalised_edition(editions)
            plain = editions.select { |e| e.language.to_s.empty? }
            plain.find { |e| e.numberonly != "true" } || plain.first ||
              editions.first
          end
        end
      end
    end
  end
end
