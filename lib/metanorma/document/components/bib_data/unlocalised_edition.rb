# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module BibData
        # Map every Presentation XML edition so Lutaml can write them back
        # inside a document. Covers read a single edition using the same
        # preference as IsoDoc's collapse_lang_variants!.
        module UnlocalisedEdition
          def self.prepended(model)
            model.extend XmlMapping
          end

          # Flavours can repeat the old singular mapping in their xml block.
          # Lutaml retains both targets for the same element, so keep only
          # the collection rule before the mapping is finalised.
          module XmlMapping
            def xml(*args, &block)
              return super unless block

              super do
                instance_eval(&block)
                rules = Array(elements_hash["edition"])
                next unless rules.any? { |rule| rule.to == :edition_variants }

                rules.reject! { |rule| rule.to == :edition }
              end
            end
          end

          def edition
            unlocalised_edition(Array(@edition_variants)) || super
          end

          # Assigning a replacement discards the old copies. Selecting one
          # of the parsed objects for the singular JSON field keeps them.
          def edition=(value)
            super
            return if @edition &&
              Array(@edition_variants).any? { |e| e.equal?(@edition) }

            self.edition_variants = @edition && [@edition]
          end

          # Constructors and older JSON can supply just the singular field.
          def edition_variants
            read = super
            Array(read).empty? && edition ? [edition] : read
          end

          def edition_variants=(editions)
            super
            # Lutaml supplies nil for an omitted collection after reading
            # the singular field. An explicit empty collection clears it.
            return if editions.nil?

            self.edition = unlocalised_edition(Array(@edition_variants))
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
