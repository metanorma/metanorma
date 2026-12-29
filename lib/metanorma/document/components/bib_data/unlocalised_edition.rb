# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module BibData
        # Presentation XML adds localised copies of edition. Models holding
        # one edition keep the unlocalised one (no or empty language,
        # preferably not numberonly), else the first, whatever the element
        # order. The copies read are kept for serialisation.
        module UnlocalisedEdition
          attr_accessor :edition_variants

          def edition_from_xml(model, value)
            attr = self.class.attributes(lutaml_register)[:edition]
            editions = [value].flatten.map do |element|
              attr.cast(element, :xml, lutaml_register)
            end
            model.edition_variants = editions
            model.edition = unlocalised_edition(editions)
          end

          def edition_to_xml(model, parent, doc)
            return unless model.edition

            variants = Array(model.edition_variants)
            variants = [model.edition] unless
              variants.any? { |e| e.equal?(model.edition) }
            variants.each { |e| doc.add_element(parent, e.to_xml) }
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
