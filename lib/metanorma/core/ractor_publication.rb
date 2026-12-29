# frozen_string_literal: true

module Metanorma
  module Core
    # Publishes a namespace's own constants as shareable data for
    # non-main Ractors. A module that owns load-time constants calls
    # {publish_constants!} from its own +publish_ractor_state!+ hook
    # instead of relying on a central namespace walk.
    module RactorPublication
      module_function

      def publish_constants!(root, tolerant: false, resolve_autoloads: true)
        queue = [root]
        seen = {}
        until queue.empty?
          mod = queue.shift
          next if seen[mod]

          seen[mod] = true
          mod.constants(false).each do |name|
            next if !resolve_autoloads && mod.autoload?(name, false)

            value = constant_value(mod, name)
            next unless value

            if value.is_a?(Module)
              queue << value if value.name&.start_with?("#{root.name}::")
            elsif !Ractor.shareable?(value)
              publish_value(value, mod, name, tolerant)
            end
          end
        end
      end

      def constant_value(mod, name)
        mod.const_get(name, false)
      rescue NameError, LoadError
        nil
      end

      def publish_value(value, mod, name, tolerant)
        Ractor.make_shareable(value)
      rescue Ractor::Error => e
        return if tolerant

        raise Ractor::Error,
              "cannot publish #{mod.name}::#{name}: #{e.message}"
      end
    end
  end
end
