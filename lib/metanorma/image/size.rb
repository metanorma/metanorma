# frozen_string_literal: true

module Metanorma
  module Image
    # A width/height pair, in pixels unless constructed in another unit.
    #
    # Sizes are immutable values. They carry the image-sizing arithmetic
    # the flavors share: parsing an explicit CSS length, filling a missing
    # side from an image's intrinsic aspect ratio, fitting a size inside a
    # box without distorting it, and converting between px, EMU and twips.
    #
    # Each flavor keeps only its policy (which box to fit into, which cap,
    # how the result is rounded); the unit table and the geometry live here.
    class Size
      # CSS reference resolution: one inch is 96 pixels.
      DPI = 96.0

      # Pixels per absolute CSS unit at DPI.
      UNIT_PX = {
        "px" => 1.0,
        "pt" => DPI / 72.0,
        "pc" => 12.0 * DPI / 72.0,
        "in" => DPI,
        "cm" => DPI / 2.54,
        "mm" => DPI / 25.4,
        "q" => DPI / 101.6,
      }.freeze

      # EMU per unit (1 inch = 914400 EMU; 1 twip = 635 EMU).
      EMU_PER = {
        emu: 1, twips: 635, px: 9_525, pt: 12_700, pc: 152_400,
        "in": 914_400, cm: 360_000, mm: 36_000, q: 9_000,
      }.freeze

      EMU_PER_PX = 9_525
      TWIPS_PER_PX = 15
      EMU_PER_TWIP = 635
      EMU_PER_INCH = 914_400
      EMU_PER_CM = 360_000
      EMU_PER_MM = 36_000

      ROUNDINGS = %i[round ceil floor truncate].freeze
      private_constant :ROUNDINGS

      attr_reader :width, :height, :unit

      def initialize(width, height, unit: :px)
        @width = width
        @height = height
        @unit = unit.to_sym
        freeze
      end

      # Parses an explicit CSS length into pixels.
      #
      # Recognises a bare number (pixels), px, pt, pc, in, cm, mm, q and
      # percentage; "auto", a blank string, an unknown unit and anything
      # unparseable return nil. A percentage needs +percent_of+ (the
      # axis' intrinsic length in pixels); without it, "%" is nil.
      #
      # +rounding+:
      #   nil     - leave the computed value as a Float (OGC's explicit
      #             pixel sizes keep their fraction until the final read)
      #   :css    - the ImageResize rule: px and % truncate to an Integer,
      #             physical units round (ITU's ITU-T DOCX sizing)
      # +default_unit+ is the unit a bare number carries (pixels by
      # default; ISO's bare-number convention is pixels for block images
      # and twips for some inline/table callers).
      # +positive+ drops zero and negative sizes (OGC ignores them).
      def self.parse_px(value, dpi: DPI, percent_of: nil, rounding: nil,
                        positive: false, default_unit: "px")
        return nil if value.nil?

        text = value.to_s.strip.downcase
        return nil if text.empty? || text == "auto"

        default = default_unit.to_s
        default = "px" if default.empty?
        unless default == "px" || UNIT_PX.key?(default)
          raise ArgumentError, "unknown default unit: #{default_unit.inspect}"
        end

        if (bare = /\A\d+(?:\.\d+)?\z/.match(text))
          px = px_from_unit(bare[0].to_f, default, dpi: dpi,
                                                percent_of: percent_of)
          if rounding == :css
            px = %w[px %].include?(default) ? px.to_i : px.round
          end
          return positive && !px.positive? ? nil : px
        end

        match = /\A([-+]?[0-9]*\.?[0-9]+)([a-z%]+)\z/.match(text)
        return nil unless match

        number = match[1].to_f
        unit = match[2]
        px = px_from_unit(number, unit, dpi: dpi, percent_of: percent_of)
        return nil if px.nil?

        if rounding == :css
          px = %w[px %].include?(unit) ? px.to_i : px.round
        end
        return nil if positive && !px.positive?

        px
      end

      def self.px_from_unit(number, unit, dpi:, percent_of:)
        case unit
        when "%"
          return nil if percent_of.nil?

          percent_of * (number / 100.0)
        when "px"
          number
        else
          factor = UNIT_PX[unit]
          return nil unless factor

          factor = factor * dpi / DPI unless dpi == DPI
          number * factor
        end
      end
      private_class_method :px_from_unit

      # Parses an explicit length directly into EMU, the unit the ISO DOCX
      # renderer works in. Bare numbers carry +default_unit+ (pixels;
      # :twips serves the legacy inline/table convention); pt keeps the
      # legacy twips intermediate (value * 20 twips, then 635 EMU per
      # twip); px, cm, in, mm and pc use the exact EMU factors. A value
      # whose unit is unknown falls back to its integer prefix (the ISO
      # renderer's historical parse_dimension fallback).
      def self.parse_emu(value, default_unit: :px)
        return nil if value.nil?

        text = value.to_s
        return nil if text == "auto"
        if /\A\d+(?:\.\d+)?\z/.match?(text)
          return bare_emu(text, default_unit)
        end

        case text
        when /\A([-+]?[0-9]*\.?[0-9]+)pt\z/i
          (Regexp.last_match(1).to_f * 20).to_i * EMU_PER_TWIP
        when /\A([-+]?[0-9]*\.?[0-9]+)px\z/i
          (Regexp.last_match(1).to_f * EMU_PER_PX).to_i
        when /\A([-+]?[0-9]*\.?[0-9]+)cm\z/i
          (Regexp.last_match(1).to_f * EMU_PER_CM).to_i
        when /\A([-+]?[0-9]*\.?[0-9]+)in\z/i
          (Regexp.last_match(1).to_f * EMU_PER_INCH).to_i
        when /\A([-+]?[0-9]*\.?[0-9]+)mm\z/i
          (Regexp.last_match(1).to_f * EMU_PER_MM).to_i
        when /\A([-+]?[0-9]*\.?[0-9]+)pc\z/i
          (Regexp.last_match(1).to_f * 12 * 20).to_i * EMU_PER_TWIP
        else
          text.to_i
        end
      end

      def self.bare_emu(text, default_unit)
        unit = default_unit.to_s
        unit = "px" if unit.empty?
        number = text.to_f
        case unit
        when "px" then (number * EMU_PER_PX).round
        when "pt" then (number * 20).to_i * EMU_PER_TWIP
        when "cm" then (number * EMU_PER_CM).to_i
        when "in" then (number * EMU_PER_INCH).to_i
        when "mm" then (number * EMU_PER_MM).to_i
        when "pc" then (number * 12 * 20).to_i * EMU_PER_TWIP
        when "twips", "twip" then text.to_i * EMU_PER_TWIP
        else
          raise ArgumentError, "unknown default unit: #{default_unit.inspect}"
        end
      end
      private_class_method :bare_emu

      # Rounds +value+ with :round, :ceil, :floor or :truncate; nil leaves
      # the value untouched.
      def self.round_value(value, rounding)
        return value if value.nil? || rounding.nil?

        unless ROUNDINGS.include?(rounding)
          raise ArgumentError, "unknown rounding: #{rounding.inspect}"
        end

        case rounding
        when :round then value.round
        when :ceil then value.ceil
        when :floor then value.floor
        when :truncate then value.to_i
        end
      end

      def complete?
        !width.nil? && !height.nil?
      end

      def empty?
        width.nil? && height.nil?
      end

      def to_a
        [width, height]
      end

      def ==(other)
        other.is_a?(Size) && width == other.width &&
          height == other.height && unit == other.unit
      end
      alias eql? ==

      def hash
        [width, height, unit].hash
      end

      def inspect
        "#<#{self.class.name} width=#{width.inspect} " \
          "height=#{height.inspect} unit=#{unit.inspect}>"
      end

      # Fills a missing side from +intrinsic+'s aspect ratio, keeping the
      # side the caller gave. A nil side is missing; with
      # +zero_as_missing: true+ a zero side is missing too (the
      # ImageResize rule the ITU DOCX renderer inherits). Both sides
      # missing leaves the size as it was: picking the intrinsic size in
      # that case is the caller's decision.
      #
      # +rounding+ applies to the derived side only (nil keeps the Float
      # the ratio gives; :round is the ISO renderer's rule, :floor the
      # legacy integer-pixel ImageResize rule).
      def fill(intrinsic, zero_as_missing: false, rounding: nil)
        return self if intrinsic.nil? || !intrinsic.complete?

        w = width
        h = height
        missing = ->(side) { side.nil? || (zero_as_missing && side.zero?) }

        if missing.call(h) && !missing.call(w) &&
            !intrinsic.width.to_f.zero?
          h = self.class.round_value(
            (w * intrinsic.height).fdiv(intrinsic.width), rounding
          )
        end
        if missing.call(w) && !missing.call(h) &&
            !intrinsic.height.to_f.zero?
          w = self.class.round_value(
            (h * intrinsic.width).fdiv(intrinsic.height), rounding
          )
        end

        Size.new(w, h, unit: unit)
      end

      # Scales down to fit inside the box, preserving the aspect ratio,
      # by the ImageResize rule: cap height first, then width, rounding
      # each derived side (default :ceil; :floor is the legacy
      # integer-pixel ImageResize arithmetic the ITU DOCX renderer used).
      def shrink_to_fit(max_width, max_height, rounding: :ceil)
        return self unless complete?

        w = width
        h = height
        if max_height && h > max_height
          w = self.class.round_value((w * max_height).fdiv(h), rounding)
          h = max_height
        end
        if max_width && w > max_width
          h = self.class.round_value((h * max_width).fdiv(w), rounding)
          w = max_width
        end
        Size.new(w, h, unit: unit)
      end

      # Scales down to fit inside the box, preserving the aspect ratio,
      # with one scale factor for both sides: the tighter bound decides
      # and lands exactly on its limit, the other side follows.
      # +rounding+: nil keeps the Float (OGC), :truncate cuts the derived
      # side toward zero (the ISO renderer's .to_i).
      # +preserve_ratio: false clamps each side to its bound independently.
      def fit_within(max_width, max_height, rounding: nil, preserve_ratio: true)
        return self unless complete?

        unless preserve_ratio
          w = max_width && width > max_width ? max_width : width
          h = max_height && height > max_height ? max_height : height
          return self if w == width && h == height

          return Size.new(self.class.round_value(w, rounding),
                          self.class.round_value(h, rounding), unit: unit)
        end

        ratios = []
        ratios << [:width, max_width.fdiv(width)] if max_width && width > max_width
        ratios << [:height, max_height.fdiv(height)] if max_height && height > max_height
        return self if ratios.empty?

        limiting, factor = ratios.min_by(&:last)
        w = limiting == :width ? max_width : width * factor
        h = limiting == :height ? max_height : height * factor
        Size.new(self.class.round_value(w, rounding),
                 self.class.round_value(h, rounding), unit: unit)
      end

      # Converts both sides to +target+ (:px, :pt, :pc, :in, :cm, :mm, :q,
      # :twips or :emu), preserving nil sides. +rounding+ (if given) rounds
      # each converted value.
      def to(target, rounding: nil)
        target = target.to_sym
        return self if target == unit && rounding.nil?

        factor = EMU_PER.fetch(unit).fdiv(EMU_PER.fetch(target))
        Size.new(self.class.round_value(width && width * factor, rounding),
                 self.class.round_value(height && height * factor, rounding),
                 unit: target)
      end

      def to_px(rounding: nil)
        to(:px, rounding: rounding)
      end

      def to_pt(rounding: nil)
        to(:pt, rounding: rounding)
      end

      def to_in(rounding: nil)
        to(:in, rounding: rounding)
      end

      def to_cm(rounding: nil)
        to(:cm, rounding: rounding)
      end

      def to_mm(rounding: nil)
        to(:mm, rounding: rounding)
      end

      def to_emu(rounding: nil)
        to(:emu, rounding: rounding)
      end

      def to_twips(rounding: nil)
        to(:twips, rounding: rounding)
      end
    end
  end
end
