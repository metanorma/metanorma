# frozen_string_literal: true

require "yaml"

module Metanorma
  module Document
    class Builder
      # Localized document labels from the isodoc i18n label packs
      # (lib/isodoc-yaml/i18n-<lang>.yaml).
      class Labels
        PACKS_GLOB = File.expand_path("../../../isodoc-yaml/i18n-*.yaml",
                                      __dir__)

        class << self
          def default
            @default ||= new
          end

          def reset!
            @default = nil
          end
        end

        def initialize(packs_glob: PACKS_GLOB)
          @packs = load_packs(packs_glob)
        end

        # The label for +key+ in the language's pack, falling back to the
        # English pack.
        def label(key, language: nil)
          value = lookup(language, key)
          value = lookup("en", key) if value.nil?
          value&.strip
        end

        private

        def lookup(language, key)
          pack = pack_for(language) or return
          value = pack[key.to_s]
          value.is_a?(String) ? value : nil
        end

        def pack_for(language)
          return unless language

          tag = language.to_s
          @packs[tag] ||
            @packs.find { |k, _| k.casecmp(tag).zero? }&.last ||
            @packs.find do |k, _|
              k.split("-").first.casecmp(tag.split("-").first).zero?
            end&.last
        end

        def load_packs(glob)
          raw = Dir.glob(glob).to_h do |path|
            tag = File.basename(path, ".yaml").sub(/\Ai18n-/, "")
            [tag, YAML.safe_load_file(path, aliases: true) || {}]
          end
          raw.transform_values do |pack|
            base = pack["inherits"]
            base && raw[base] ? raw[base].merge(pack) : pack
          end
        end
      end
    end
  end
end
