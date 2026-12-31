# frozen_string_literal: true

require "yaml"

module Metanorma
  module Document
    # Declarative clause types: a section's type is declared in data as a
    # set of i18n label keys (plus optional synonyms), and resolved by the
    # authored title in every language the label packs carry. Nothing in
    # the engine privileges one language: the index is built from the
    # localized titles of every shipped pack.
    #
    #   types = ClauseTypes.default
    #   entry = types.type_for("Termes et définitions", language: "fr")
    #   entry.type     # => "terms"
    #   entry.element  # => "terms"
    #   entry.attributes # => {"type" => ...}
    #   entry.variant  # => "abbreviated_terms" (definitions only)
    #
    # An authored type wins over the title (callers check the authored
    # declaration first); an unrecognised title resolves to nil (a plain
    # clause).
    class ClauseTypes
      Entry = Struct.new(:type, :element, :attributes, :variant, :language,
                         keyword_init: true)

      DATA_PATH = File.expand_path("../../../data/clause_types.yml", __dir__)
      PACKS_GLOB = File.expand_path("../../isodoc-yaml/i18n-*.yaml", __dir__)

      class << self
        def default
          @default ||= new
        end

        def reset!
          @default = nil
        end
      end

      def initialize(data_path: DATA_PATH, packs_glob: PACKS_GLOB)
        @types = load_types(data_path)
        @index = build_index(load_locales(packs_glob))
      end

      # The declared entry for an authored type name (`[type=terms]`); nil
      # when the type is not declared in the clause-type data.
      def entry_for_type(type)
        name = type.to_s.strip
        return nil if name.empty?

        decl = @types[name]
        if decl
          return Entry.new(type: name, element: decl["element"].to_s,
                           attributes: decl["attributes"] || {},
                           variant: variant_for(name, decl), language: nil)
        end
        @types.each do |type_name, candidate|
          variants = candidate["variants"] || {}
          next unless variants.value?(name)

          return Entry.new(type: type_name,
                           element: candidate["element"].to_s,
                           attributes: candidate["attributes"] || {},
                           variant: name, language: nil)
        end
        nil
      end

      # Classify an authored section title; nil when no declared type
      # recognises it. +languages+ restricts the label packs the title may
      # be recognised from (nil reads every shipped pack).
      def type_for(title, language: nil, languages: nil)
        key = normalize(title)
        return nil if key.empty?

        candidates = @index.fetch(key, nil)
        return nil if candidates.nil? || candidates.empty?

        if languages
          wanted = Array(languages).map { |lang| lang.to_s.downcase[0, 2] }
          candidates = candidates.select do |candidate|
            wanted.include?(candidate.language.to_s.downcase[0, 2])
          end
          return nil if candidates.empty?
        end
        pick(candidates, language)
      end

      def normalize(title)
        text = title.to_s
          .gsub(%r{<index>.*?</index>}m, "")
          .gsub(%r{<fn[^<>]*>.*?</fn>}m, "")
          .gsub(/<[^<>]+>/, "")
        text.gsub(/\s+/, " ").strip.downcase.sub(/\.\z/, "").strip
      end

      private

      def variant_for(name, decl)
        variants = decl["variants"] || {}
        return variants[name] if variants.key?(name)
        return name if variants.value?(name)

        nil
      end

      def load_types(path)
        data = YAML.safe_load_file(path, aliases: true) || {}
        (data["types"] || {}).to_h do |type, decl|
          [type.to_s, decl || {}]
        end
      end

      # language tag => labels hash. A pack that `inherits` another layers
      # over its base (the delta's keys win).
      def load_locales(glob)
        raw = Dir.glob(glob).to_h do |path|
          tag = File.basename(path, ".yaml").sub(/\Ai18n-/, "")
          [tag, YAML.safe_load_file(path, aliases: true) || {}]
        end
        raw.transform_values do |pack|
          base = pack["inherits"]
          base && raw[base] ? raw[base].merge(pack) : pack
        end
      end

      def build_index(locales)
        index = {}
        @types.each do |type, decl|
          add_type_entries(index, type, decl, locales)
        end
        index
      end

      def add_type_entries(index, type, decl, locales)
        element = decl["element"].to_s
        attributes = decl["attributes"] || {}
        variants = decl["variants"] || {}
        Array(decl["title_keys"]).each do |key|
          locales.each do |lang, labels|
            title = labels[key]
            next unless title.is_a?(String)

            add_entry(index, title, type, element, attributes, variants[key], lang)
          end
        end
        Array(decl["synonyms"]).each do |title|
          add_entry(index, title, type, element, attributes, nil, "en")
        end
      end

      def add_entry(index, title, type, element, attributes, variant, lang)
        key = normalize(title)
        return if key.empty?

        (index[key] ||= []) << Entry.new(type: type, element: element,
                                         attributes: attributes,
                                         variant: variant, language: lang)
      end

      # Prefer the document's language, then English, then French, then any
      # declared title (the declaration order otherwise stays stable).
      def pick(candidates, language)
        return candidates.first if language.to_s.empty?

        lang = language.to_s.downcase[0, 2]
        candidates.find { |c| c.language.to_s.downcase[0, 2] == lang } ||
          candidates.find { |c| c.language == "en" } ||
          candidates.find { |c| c.language == "fr" } ||
          candidates.first
      end
    end
  end
end
