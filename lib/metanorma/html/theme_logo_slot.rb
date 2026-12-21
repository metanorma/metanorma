# frozen_string_literal: true

module Metanorma
  module Html
    # One layout consumption declaration: which (use × style) mark combos
    # a render slot draws, per publisher and document language, resolved
    # at render time against the theme's `logos` records.
    #
    # - slot: the engine's layout position (cover, inner-cover, header,
    #   back-cover, ...). Engine-owned names; the theme declares what each
    #   draws, with whatever matrix size it legitimately carries (1, 3,
    #   5+ styles).
    # - use + style: the primary combo the slot emits; one entry per
    #   combo, all entries emitted as tagged spans (CSS selects the
    #   active one client-side).
    # - fallback_use + fallback_style: the slot's EXPLICITLY declared
    #   fallback combo, tried when the primary combo has no record.
    #   Fallbacks live here as data, nowhere in the mechanism.
    class ThemeLogoSlot < Lutaml::Model::Serializable
      attribute :slot, :string
      attribute :use, :string
      attribute :style, :string
      attribute :fallback_use, :string
      attribute :fallback_style, :string
    end
  end
end
