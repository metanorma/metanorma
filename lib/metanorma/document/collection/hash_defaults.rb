# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Lutaml seeds defaulted hash attributes with an identity-tracking Hash
      # subclass carrying an owner reference. Mutating that value through the
      # reader and then serializing the model through a YAML mapping can emit
      # the owner cycle. Converting the default wrapper to a plain Hash through
      # the writer keeps hash attributes plain data and mutation-safe.
      module HashDefaults
        def self.included(base)
          base.extend(ClassMethods)
        end

        module ClassMethods
          def hash_attribute(name)
            attribute name, :hash, default: -> { {} }
            original = instance_method(name)
            define_method(name) do |*args|
              value = original.bind_call(self, *args)
              return value unless args.empty? && value.is_a?(::Hash) &&
                !value.instance_of?(::Hash)

              plain = value.each_with_object({}) do |(key, item), hash|
                hash[key] = item
              end
              public_send(:"#{name}=", plain)
              public_send(name)
            end
          end
        end
      end
    end
  end
end
