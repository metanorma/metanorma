# frozen_string_literal: true

module Metanorma
  module Html
    # One publisher mark file, one record. A theme's `logos` collection is
    # the single source of truth of its marks: every file is exactly one
    # record, and the dimensions (publisher, use, style, lang) are data
    # values — a new variant type is a new `use` or `style` value, never
    # an engine schema change.
    #
    # Dimensions:
    # - publisher: the SSOT publisher name (matches the bibdata string).
    # - use: the layout/asset family the file serves (cover, inner-cover,
    #   header, back-cover, tile-desc, tile-mark, ...), open vocabulary.
    # - style: the asset style (color-light, color-dark, bw, grayscale,
    #   sepia, reversed, ...), open vocabulary. The web light/dark pair is
    #   the color-light / color-dark styles; the engine stylesheet toggles
    #   those two by reader preference, every other style renders as-is.
    # - lang: the language the mark is authored for; omitted on
    #   language-independent marks (a record without lang covers every
    #   document language — a record with lang matches that language only).
    class ThemeLogo < Lutaml::Model::Serializable
      attribute :publisher, :string
      attribute :use, :string
      attribute :style, :string
      attribute :lang, :string
      attribute :file, :string
    end
  end
end
