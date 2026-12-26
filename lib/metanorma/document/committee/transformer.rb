# frozen_string_literal: true

module Metanorma
  module Document
    module Committee
      # Reads a parsed presentation-XML document model and emits the one
      # committee shape for every committee contributor it carries. A
      # contributor that is not a committee contributor, or whose
      # organization no mapping reads, is passed through unchanged; the
      # document itself is never mutated.
      #
      #   transformer = Metanorma::Document::Committee::Transformer.new(
      #     register: Metanorma::Document::Committee::Register.new("register"),
      #   )
      #   result = transformer.call(document)
      #   result.contributors   # the document's contributors, the committee
      #                         # ones rewritten to the one shape
      #   result.unresolved     # the references the register could not resolve
      class Transformer
        include Metanorma::Document::ModelAccess

        # @param register [Committee::Register] the unit register
        def initialize(register:)
          @register = register
        end

        # @param document [Lutaml::Model::Serializable] a parsed
        #   presentation-XML document model (any flavour root)
        # @return [Committee::Result]
        def call(document)
          unresolved = []
          contributors = vals(val(document, :bibdata), :contributor).map do |contributor|
            mapping = Mappings.resolve(contributor)
            if mapping&.committee?(contributor)
              mapping.map(contributor, date: document_date(document),
                                       register: @register, unresolved: unresolved)
            else
              contributor
            end
          end
          Result.new(contributors: contributors,
                     unresolved: unresolved.uniq { |entry| [entry.scheme, entry.notation] })
        end

        private

        # The date a unit reference is meant at: the published date where the
        # document states one, else the updated date, else the created date,
        # else the first date it states. Never invented.
        def document_date(document)
          dates = vals(val(document, :bibdata), :date)
          %w[published updated created].each do |type|
            dates.each do |date|
              on = date_value(date)
              return on if val(date, :type).to_s == type && on
            end
          end
          dates.filter_map { |date| date_value(date) }.first
        end

        # Relaton states a date as its +at+ instant (a +from+/+to+ range
        # or free text otherwise); the earlier bibdata model spelled the
        # instant +on+ with a content child.
        def date_value(date)
          %i[at from to text].each do |reader|
            value = val(date, reader)
            next if value.nil?

            content = val(value, :content)
            text = value.is_a?(String) ? value : Array(content).join
            text = value.to_s if text.empty?
            return text unless text.empty?
          end
          nil
        end
      end
    end
  end
end
