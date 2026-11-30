# frozen_string_literal: true

module Metanorma
  module Core
    # The composition-layer API over the flavor/taste table. Replaces
    # the former scattered mechanisms: Registry-only processor dispatch,
    # FlavorLoader.taste2flavor, CLI hand-merged dictionaries, and the
    # renderer registries the harness once carried.
    module Flavors
      class << self
        def table
          @table ||= begin
            # Pull the metanorma-taste registrations when the table is
            # first consulted: this gem depends on metanorma-taste, but
            # the taste's own boot may have run before Core::Flavors
            # was defined, in which case its register! early-returns.
            # Without this pull the table stays empty and every taste
            # fails to resolve ("Please specify a standard type").
            # Assign the table before the pull: the registration itself
            # consults it, and re-entering the ||= would recurse.
            table = FlavorRegistry.new
            @table = table
            defined?(Metanorma::Taste::FlavorRegistration) &&
              Metanorma::Taste::FlavorRegistration.register!
            @table
          end
        end

        def register(flavor)
          table.register(flavor)
        end

        # Compile-time: canonical flavor entry for a stdtype name
        # (taste chains resolved), loading its gem if needed.
        def resolve(type)
          canonical = table.canonical(type)
          return nil unless canonical

          unless backends.include?(canonical.name)
            require canonical.gem
          end
          canonical
        end

        # Render-time: renderer class for (document, format).
        def renderer_for(document, format:, **options)
          table.renderer_for(format, document, **options)
        end

        def flavor_for(document)
          table.flavor_for(document)
        end

        def find(name)
          table.find_by_name(name)
        end

        def model_root_class_for(name)
          table.model_root_class_for(name)
        end

        def engine_for(type, kind:, override: nil)
          table.engine_for(type, kind: kind, override: override)
        end

        # Tastes of a given base flavor (for dictionaries/projections).
        def tastes_of(base)
          table.select { |f| f.taste? && f.base_flavor == base.to_sym }
        end

        def available_tastes
          table.select(&:taste?).map(&:name)
        end

        private

        def backends
          Metanorma::Registry.instance.supported_backends
        rescue NameError
          []
        end
      end
    end
  end
end
