# frozen_string_literal: true

module Metanorma
  module Util
    # Weight matching over the cuts fontist located for an installed family:
    # one { family:, style:, path:, weight: } entry per cut, as
    # Fontist::Font.weights_for returns them.
    #
    # A fonts_manifest entry declares the weights a flavor needs; this module
    # answers, for one declared weight, which installed cut serves it. The
    # rule is the CSS font matching algorithm restricted to weight (CSS Fonts
    # Level 4, 5.3 "Finding the matching faces"): an exact cut wins, otherwise
    # the nearest cut in the direction CSS prescribes for the requested weight,
    # so the face chosen here is the face a CSS-conformant renderer would pick
    # from the same family.
    module FontWeights
      # Normal: the lightest weight of the band CSS searches upward first.
      NORMAL = 400

      # Medium: the heaviest weight of that band.
      MEDIUM = 500

      # cuts    — the located cuts of one family; a cut whose weight fontist
      #           could not establish carries nil and takes no part.
      # desired — a declared weight.
      # Returns the weight of the matching cut, or nil when no cut carries a
      # weight. The answer is the weight rather than the cut because several
      # cuts share one weight (an upright and an italic face), and every cut
      # at that weight is wanted.
      def self.match(cuts, desired)
        available = cuts.filter_map { |cut| cut[:weight] }.uniq.sort
        return nil if available.empty?
        return desired if available.include?(desired)

        candidates(available, desired).first
      end

      # The weights to try, in the order CSS prescribes for +desired+.
      def self.candidates(weights, desired)
        if desired < NORMAL
          below(weights, desired) + above(weights, desired)
        elsif desired <= MEDIUM
          above(weights, desired, MEDIUM) + below(weights, desired) +
            above(weights, MEDIUM)
        else
          above(weights, desired) + below(weights, desired)
        end
      end

      # Weights lighter than +weight+, heaviest first.
      def self.below(weights, weight)
        weights.reverse.select { |w| w < weight }
      end

      # Weights heavier than +weight+, lightest first, up to +bound+ when
      # one is given.
      def self.above(weights, weight, bound = nil)
        weights.select { |w| w > weight && (bound.nil? || w <= bound) }
      end
      private_class_method :candidates, :below, :above
    end
  end
end
