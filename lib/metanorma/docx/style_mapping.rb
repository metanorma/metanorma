# frozen_string_literal: true

require "yaml"

module Metanorma
  module Docx
    # Maps the semantic style keys the renderers ask for (:note,
    # :heading2, :figure_title ...) to Word styleIds, and carries the
    # definitions of those styles (StyleSheet writes them).
    #
    # Loaded from style_mapping.yml next to this file, or from a flavor's
    # own file with the same keys.
    #
    # Strict by design: lookup methods return the configured value or
    # nil. Callers that need a hard guarantee go through StyleResolver,
    # which raises UnknownStyleError on a miss.
    class StyleMapping
      DEFAULT_PATH = File.join(__dir__, "style_mapping.yml")

      attr_reader :paragraph_styles, :character_styles, :numbering, :spacing,
                  :auto_numbered_styles, :style_definitions

      def initialize(config_path: nil)
        data = YAML.load_file(config_path || DEFAULT_PATH)
        @paragraph_styles = symbolize_keys(data.fetch("paragraph_styles", {}))
        @character_styles = symbolize_keys(data.fetch("character_styles", {}))
        @numbering = symbolize_keys(data.fetch("numbering", {}))
        @auto_numbered_styles = Set.new(data.fetch("auto_numbered_styles", []))
        @spacing = symbolize_keys(data.fetch("spacing", {}))
        @style_definitions = data.fetch("styles", {})
      end

      def paragraph_style(key)
        @paragraph_styles[key.to_sym]
      end

      # Extra spacing (twips) for +key+, or nil when unset.
      def spacing_for(key)
        @spacing[key.to_sym]
      end

      def character_style(key)
        @character_styles[key.to_sym]
      end

      # Whether the styleId numbers its paragraphs itself (numPr in the
      # style), in which case inline autonum carriers in titles are
      # stripped. Always false for the basic styles.
      def auto_numbered_style?(style_id)
        return false unless style_id

        @auto_numbered_styles.include?(style_id.to_s)
      end

      def heading_style(level)
        @paragraph_styles[:"heading#{level}"]
      end

      def annex_heading_style(level)
        @paragraph_styles[:"annex_heading#{level}"]
      end

      def numbering_id(key)
        entry = @numbering[key.to_sym]
        case entry
        when Hash then entry["num_id"] || entry[:num_id]
        when Integer then entry
        end
      end

      private

      def symbolize_keys(hash)
        hash.to_h { |k, v| [k.to_sym, v] }
      end
    end
  end
end
