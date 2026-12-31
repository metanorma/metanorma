# frozen_string_literal: true

module Metanorma
  module Core
    # One entry in the flavor/taste table — the single source of truth
    # for flavor identity across the ecosystem.
    #
    # A FLAVOR entry (base_flavor nil): a document model family — model
    # root, processor, per-format renderers, pubid module, gem name.
    # A TASTE entry (base_flavor set): a config-only variant of a flavor
    # — no model of its own; it carries the publisher discriminator,
    # branding directory, and doctype map, and inherits everything else
    # through its base chain.
    #
    # renderers values: a renderer class, or a Proc resolver taking
    # (document, **options) and returning a class — flavor-owned variant
    # selection (publisher/profile/doctype). Returning nil falls through
    # to the next matching entry.
    #
    # label_style: the flavor's LADL label-style profile — a profile
    # path, or a Proc resolver taking the document and returning one,
    # for a flavor whose documents number differently (IHO's S-4 Part
    # documents carry their own numbers). Every output of the document
    # asks the flavor table for its profile; a flavor without one keeps
    # the profile found on disk for it.
    class Flavor
      ENGINE_OPTIONS = {
        html_engine: %i[document].freeze,
      }.freeze

      attr_reader :name, :base_flavor, :gem, :model_root, :processor,
                  :renderers, :pubid_module, :branding_dir,
                  :publisher_abbr, :doctype_map, :semantic_input,
                  :html_engine, :label_style, :converter

      def self.engine_choice(kind, value)
        choices = ENGINE_OPTIONS.fetch(kind) do
          raise ArgumentError, "Unknown engine kind #{kind.inspect}"
        end
        return nil if value.nil?

        choice = value.to_sym if value.is_a?(String) || value.is_a?(Symbol)
        return choice if choices.include?(choice)

        raise ArgumentError,
              "Unknown #{kind} #{value.inspect}; expected #{choices.join(' or ')}"
      end

      def initialize(name:, base_flavor: nil, gem: nil, model_root: nil,
                     processor: nil, renderers: {}, pubid_module: nil,
                     branding_dir: nil, publisher_abbr: nil, doctype_map: {},
                     semantic_input: false, html_engine: nil, label_style: nil,
                     converter: nil)
        @name = name&.to_sym
        @base_flavor = base_flavor&.to_sym
        @gem = gem || "metanorma-#{name}"
        @model_root = model_root
        @processor = processor
        @renderers = renderers
        @pubid_module = pubid_module
        @branding_dir = branding_dir
        @publisher_abbr = publisher_abbr
        @doctype_map = doctype_map
        @semantic_input = semantic_input
        @html_engine = self.class.engine_choice(:html_engine, html_engine)
        @label_style = label_style
        @converter = converter
      end

      def taste? = !!base_flavor

      # The flavor's semantic converter class (Metanorma::<Flavor>::Converter):
      # the class itself when the registration declared one, else the class
      # the flavor converter registered in Metanorma's converter registry.
      def converter_class
        return converter if converter

        defined?(Metanorma::Standoc::ConverterRegistry) or return nil
        Metanorma::Standoc::ConverterRegistry.for(name) ||
          (base_flavor &&
            Metanorma::Standoc::ConverterRegistry.for(base_flavor))
      end

      # The label-style profile the flavor declares for this document, or
      # nil when it declares none. A document-dependent resolver takes
      # nil as "the flavor's default profile".
      def label_style_for(document)
        return nil if label_style.nil?

        label_style.is_a?(Proc) ? label_style.call(document) : label_style
      end

      def renderer_for(format, document, **options)
        entry = renderers[format]
        return nil unless entry

        entry.is_a?(Proc) ? entry.call(document, **options) : entry
      end

      def matches?(document_class, document = nil)
        return false unless document_class.is_a?(Class)

        root = model_root_class
        return false unless root
        return false unless document_class <= root
        return true unless taste? && publisher_abbr

        publisher_matches?(document)
      end

      # A taste stacked over its base shares the base's model root, so
      # the class check alone cannot discriminate: several tastes
      # (wmo, iala, icc over iho/standoc roots) match the same document
      # class. The taste's publisher abbreviation against the document
      # bibdata is the discriminator. Same reading as metanorma-taste's
      # renderer gate: first author contributor carrying a non-empty
      # organization abbreviation. A document without bibdata (probe
      # fixtures, internal probes) cannot be attributed to a taste — the
      # base flavor serves it; a bibdata that names no author
      # abbreviation cannot claim the taste either.
      def publisher_matches?(document)
        return false unless document.respond_to?(:bibdata)

        contributors = document.bibdata&.contributor
        return false unless contributors

        contributors.each do |c|
          roles = c.respond_to?(:role) ? Array(c.role) : []
          author = roles.any? do |r|
            (r.respond_to?(:type) ? r.type : r.to_s) == "author"
          end
          next unless author

          org = c.respond_to?(:organization) ? c.organization : nil
          next unless org

          abbrev = org.respond_to?(:abbreviation) ? org.abbreviation : nil
          abbrev = abbreviation_text(abbrev)
          return abbrev == publisher_abbr unless abbrev.empty?
        end
        false
      end

      # The abbreviation as text. The Relaton bibliographic record carries
      # it as a LocalizedString (a content collection), where the earlier
      # bibdata model gave a plain String.
      def abbreviation_text(value)
        return "" if value.nil?
        return value if value.is_a?(String)
        if value.is_a?(Array)
          return value.map { |item| abbreviation_text(item) }.join(" ")
        end
        return abbreviation_text(value.content) if value.respond_to?(:content)

        value.to_s
      end

      def model_root_class
        return @model_root_class if @model_root_class

        # Never cache a miss: the flavor gem may load after the first
        # lookup (lazy string roots resolve once the owning gem is
        # required), and a cached nil would poison every later walk.
        # A broken sibling flavor (an autoload whose file raises while
        # loading, e.g. a flavor gem subclassing a removed model) must
        # not make flavor_for crash; treat its root as unresolved.
        klass = if model_root.is_a?(Class)
                  model_root
                elsif model_root
                  begin
                    Object.const_defined?(model_root) ? Object.const_get(model_root) : nil
                  rescue NameError => e
                    warn "metanorma: flavor #{name.inspect} model root " \
                         "#{model_root.inspect} could not be loaded: #{e.message}"
                    nil
                  end
                end
        @model_root_class = klass if klass
        klass
      end

      def pubid_module_const
        return nil unless pubid_module

        begin
          require "pubid"
        rescue LoadError
          return nil
        end
        Object.const_get(pubid_module.to_s)
      rescue NameError
        raise ArgumentError,
              "Flavor #{name.inspect}: pubid module #{pubid_module} could "               "not be resolved — fix the flavor's registration"
      end
    end
  end
end
