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
            # Keep the generated reader under an alias: an UnboundMethod is
            # not shareable on Ruby 3.4, but the aliased method and a Symbol
            # capture are. The defining Proc must be shareable for the
            # reader to be callable from any Ractor.
            original = :"__hash_defaults_#{name}"
            alias_method original, name
            define_method(name, &Ractor.make_shareable(proc do |*args|
              value = public_send(original, *args)
              return value unless args.empty? && value.is_a?(::Hash) &&
                !value.instance_of?(::Hash)

              plain = value.each_with_object({}) do |(key, item), hash|
                hash[key] = item
              end
              public_send(:"#{name}=", plain)
              public_send(name)
            end))
          end
        end
      end
    end
  end
end
