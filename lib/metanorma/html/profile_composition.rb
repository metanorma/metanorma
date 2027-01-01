# frozen_string_literal: true

module Metanorma
  module Html
    # One LADL profile out of a base profile file and an overlay file, as
    # the configuration asks for it: { extends: base, overrides: overlay }.
    #
    # LADL profiles do not inherit — the loader rejects a reference to an
    # instance the profile does not declare — so a flavor whose documents
    # number differently (IHO's S-4 Part documents) would restate the
    # whole flavor profile to change a template. The composition writes
    # the differences: the overlay's instances supersede the base's by
    # name, the overlay's label style supersedes the base's style, and
    # every other base instance is inherited. The composed LML source is
    # parsed by the engine's own loader, so the result is a profile like
    # any other.
    class ProfileComposition
      # "instance Name < Type {" — the header of a top-level instance.
      INSTANCE = /^instance\s+(\S+)\s+<\s*(\S+)/.freeze
      STYLE = "LabelStyle".freeze

      def initialize(base_path, overlay_path)
        @base_path = base_path
        @overlay_path = overlay_path
      end

      def apply
        Kaleidl.load_lml(composed_source)
      end

      private

      # The overlay first (its instances supersede, its style is the
      # composed style), then the base's instances the overlay does not
      # supersede — the base's label style aside, superseded whatever its
      # name.
      def composed_source
        overlay = File.read(@overlay_path)
        overridden = overlay.scan(INSTANCE).map(&:first)
        inherited = blocks(File.read(@base_path)).reject do |name, type, _|
          overridden.include?(name) || type == STYLE
        end
        [overlay, *inherited.map { |_, _, block| block }].join("\n")
      end

      # Splits LML source into its top-level instances: [name, type,
      # block text]. A block runs to the next instance header.
      def blocks(source)
        source.each_line.with_object([]) do |line, blocks|
          match = INSTANCE.match(line)
          if match
            blocks << [match[1], match[2], +line]
          elsif !blocks.empty?
            blocks.last[2] << line
          end
        end
      end
    end
  end
end
