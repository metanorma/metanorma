# frozen_string_literal: true

module Metanorma
  module Core
    # Cache of installed gem directories for the converter's
    # validation-suppression lookup (metanorma/converter/init.rb,
    # gem_suppression_config). RubyGems'
    # Gem::Specification.find_by_name reads unfrozen constants and class
    # instance variables that a non-main Ractor may not touch, so
    # {.seal!} resolves the metanorma gem directories once in the main
    # Ractor and {.dir} answers from the sealed table in workers.
    module GemDirs
      class << self
        # Run once in the main Ractor after the gems are loaded.
        def seal!
          dirs = {}
          ::Gem::Specification.each do |spec|
            next unless spec.name.start_with?("metanorma")

            dirs[spec.name] = spec.gem_dir
          end
          @sealed_dirs = Ractor.make_shareable(dirs.freeze)
        end

        def dir(name)
          sealed = @sealed_dirs
          unless Ractor.current == Ractor.main
            return sealed && sealed[name]
          end

          return sealed[name] if sealed&.key?(name)

          lookup(name)
        end

        private

        def lookup(name)
          ::Gem::Specification.find_by_name(name).gem_dir
        rescue ::Gem::LoadError
          nil
        end
      end
    end
  end
end
