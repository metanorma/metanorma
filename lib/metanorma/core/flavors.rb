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
          if Ractor.current == Ractor.main
            return @table if @table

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
          else
            Metanorma::Context.current.fetch(:metanorma_flavor_table) do
              build_ractor_table
            end
          end
        end

        def register(flavor)
          table.register(flavor)
        end

        # Publish the main Ractor's flavor table as a shareable snapshot;
        # a worker builds its own FlavorRegistry from it (see {table}).
        def publish_ractor_state!
          unless Ractor.current == Ractor.main
            raise Ractor::IsolationError,
                  "Metanorma::Core::Flavors.publish_ractor_state! must run " \
                  "in the main Ractor"
          end

          @ractor_flavors = Ractor.make_shareable(
            table.map { |flavor| flavor_descriptor(flavor) }.freeze,
          )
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

        # Compile-time: the flavor's semantic converter class for a
        # backend or flavor name (tastes resolve through their base
        # chain). The class comes from the flavor table's converter
        # field, else the converter registry the flavor converters
        # register in.
        def converter_for(type)
          entry = table.canonical(type) || table.find_by_name(type)
          entry&.converter_class ||
            (defined?(Metanorma::Standoc::ConverterRegistry) &&
              Metanorma::Standoc::ConverterRegistry.for(type))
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

        def build_ractor_table
          registry = FlavorRegistry.new
          Array(@ractor_flavors).each do |attrs|
            registry.register(Flavor.new(**attrs))
          end
          registry
        end

        def flavor_descriptor(flavor)
          Ractor.make_shareable(
            {
              name: flavor.name,
              base_flavor: flavor.base_flavor,
              gem: flavor.gem,
              model_root: flavor.model_root,
              processor: flavor.processor,
              renderers: shareable_renderers(flavor),
              pubid_module: flavor.pubid_module,
              branding_dir: flavor.branding_dir,
              publisher_abbr: flavor.publisher_abbr,
              doctype_map: Ractor.make_shareable(flavor.doctype_map),
              semantic_input: flavor.semantic_input,
              html_engine: flavor.html_engine,
              label_style: shareable_label_style(flavor),
              converter: flavor.converter_class,
            },
          )
        rescue Ractor::IsolationError => e
          raise Ractor::IsolationError,
                "cannot publish flavor #{flavor.name.inspect}: #{e.message}"
        end

        # A label style is a profile path or a document-dependent
        # resolver lambda. A resolver the flavor defines where it is
        # shareable (a frozen module constant) stays a lambda in the
        # table; one that is not shareable publishes the flavor's default
        # profile (the resolver called with no document).
        def shareable_label_style(flavor)
          Ractor.make_shareable(flavor.label_style)
        rescue Ractor::IsolationError
          value = flavor.label_style_for(nil)
          unless value.nil? || value.is_a?(String)
            raise Ractor::IsolationError,
                  "label style resolver does not resolve to a profile path"
          end

          Ractor.make_shareable(value)
        end

        # A renderer entry is either a class or a resolver lambda. The
        # flavor gems' resolver lambdas have the main object as self, so
        # they are not shareable; resolve them to the class they load.
        # A taste resolver keeps its document-dependent lambda (it returns
        # nil for a missing document, and its captured publisher string is
        # frozen so the lambda itself is shareable).
        def shareable_renderers(flavor)
          Ractor.make_shareable(flavor.renderers)
        rescue Ractor::IsolationError
          resolved = flavor.renderers.transform_values do |entry|
            value = entry.is_a?(Proc) ? entry.call(nil) : entry
            next value if value.is_a?(Class)

            raise Ractor::IsolationError,
                  "renderer resolver does not resolve to a class"
          end
          Ractor.make_shareable(resolved)
        end

        def backends
          Metanorma::Registry.instance.supported_backends
        rescue NameError
          []
        end
      end
    end
  end
end
