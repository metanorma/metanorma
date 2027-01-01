# frozen_string_literal: true

require "yaml"

module Metanorma
  module Document
    class Builder
      # Localized document labels from the i18n label packs
      # (i18n-<lang>.yaml). The core packs live in lib/metanorma/i18n-yaml;
      # a flavor registers its own pack directory (same naming) at load
      # time, and those packs layer over the core packs key by key.
      class Labels
        CORE_PACK_DIR = File.expand_path("../../i18n-yaml", __dir__)

        class << self
          def default
            @default ||= new
          end

          def reset!
            @default = nil
          end

          def pack_dirs
            @pack_dirs ||= [CORE_PACK_DIR]
          end

          def register_pack_dir(dir)
            dir = File.expand_path(dir.to_s)
            return if pack_dirs.include?(dir)

            pack_dirs << dir
            reset!
          end
        end

        def initialize(pack_dirs: self.class.pack_dirs)
          @packs = load_packs(Array(pack_dirs))
        end

        # The label for +key+ in the language's pack, falling back to the
        # English pack.
        def label(key, language: nil)
          value = lookup(language, key)
          value = lookup("en", key) if value.nil?
          value&.strip
        end

        # A nested label value, e.g. an i18n mapping block
        # (`["title_prefixes", "part"]`): the pack entry walked by keys.
        def nested_label(path, language: nil)
          keys = Array(path).map(&:to_s)
          value = lookup_path(language, keys)
          value = lookup_path("en", keys) if value.nil?
          value.is_a?(String) ? value.strip : nil
        end

        # Every distinct string the registered packs give +key+ (core packs
        # and flavor pack layers), in registration order: a localized syntax
        # token such as a formula's "where" introducer is recognized in any
        # document language without choosing one up front.
        def all_values(key)
          @packs.values.filter_map do |pack|
            value = pack[key.to_s]
            value.strip if value.is_a?(String) && !value.strip.empty?
          end.uniq
        end

        private

        def lookup_path(language, keys)
          pack = pack_for(language) or return nil
          keys.reduce(pack) do |acc, key|
            return nil unless acc.is_a?(Hash)

            acc[key]
          end
        end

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

        # Every directory's pack for a tag merges into one, in registration
        # order (later layers win); a pack's `inherits` base fills the
        # keys the pack does not state.
        def load_packs(dirs)
          raw = {}
          dirs.each do |dir|
            Dir.glob(File.join(dir, "i18n-*.yaml")).each do |path|
              tag = File.basename(path, ".yaml").sub(/\Ai18n-/, "")
              pack = YAML.safe_load_file(path, aliases: true) || {}
              raw[tag] = (raw[tag] || {}).merge(pack)
            end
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
