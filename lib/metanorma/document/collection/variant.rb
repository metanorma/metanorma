# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Variant axes: alternate content views of the same node identity
      # (edition, locale, script, language, stage, amendment, direction).
      class Variant < Lutaml::Model::Serializable
        FIELDS = %i[edition locale script language stage amendment
                    direction].freeze

        attribute :edition, :string
        attribute :locale, :string
        attribute :script, :string
        attribute :language, :string
        attribute :stage, :string
        attribute :amendment, :string
        attribute :direction, :string

        yaml do
          map "edition", to: :edition
          map "locale", to: :locale
          map "script", to: :script
          map "language", to: :language
          map "stage", to: :stage
          map "amendment", to: :amendment
          map "direction", to: :direction
        end

        json do
          map "edition", to: :edition
          map "locale", to: :locale
          map "script", to: :script
          map "language", to: :language
          map "stage", to: :stage
          map "amendment", to: :amendment
          map "direction", to: :direction
        end

        def self.key_for(variant)
          FIELDS.map { |field| variant&.public_send(field).to_s }
        end

        # Returns true when every non-empty field in +filter+ equals the
        # matching field of +node_variant+.
        def self.matches?(node_variant, filter)
          return true if filter.nil?

          fields = if filter.is_a?(Variant)
                     FIELDS.to_h { |field| [field, filter.public_send(field)] }
                   else
                     filter.to_h.transform_keys(&:to_sym)
                   end
          fields.each do |field, value|
            next unless FIELDS.include?(field)
            next if value.nil? || value.to_s.empty?
            return false if node_variant.nil?
            return false unless node_variant.public_send(field).to_s == value.to_s
          end
          true
        end

        def empty?
          FIELDS.all? { |field| public_send(field).to_s.empty? }
        end

        def key
          self.class.key_for(self)
        end

        def to_scope_hash
          FIELDS.each_with_object({}) do |field, scope|
            value = public_send(field)
            scope[field] = value unless value.to_s.empty?
          end
        end
      end
    end
  end
end
