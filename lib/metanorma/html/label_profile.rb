# frozen_string_literal: true

require_relative "profile_composition"

module Metanorma
  module Html
    # Where each flavor's LADL numbering profile lives, and whether the
    # HTML engine prints kaleidl's numbers for that flavor.
    #
    # Profiles come from their owners: the flavor gem's
    # lib/metanorma/<flavor>/label_style.lml, or the taste's
    # data/<taste>/<taste>_label_style.lml in metanorma-taste. ISO ships
    # no profile in its gem yet, so this gem carries the ISO/IEC
    # profile (from metanorma/ladl-profiles) until it does.
    #
    # A flavor prints kaleidl's numbers once the label parity run
    # (script/label_parity.rb) shows kaleidl agrees with isodoc on its
    # sample documents. Every other flavor keeps isodoc's numbers.
    module LabelProfile
      BUNDLED_DIR = File.expand_path("../../../data/label_profiles", __dir__)

      # Flavors whose numbers come from kaleidl (the parity table in the
      # numbering pull request). Others fall back to isodoc's numbers.
      # Measured 2026-12-10 with script/label_parity.rb: every sample
      # document ran with no number differing from isodoc's, except
      # where isodoc itself is wrong (ogc: a clause holding
      # <definitions> is counted twice, so isodoc skips a clause number;
      # jis: the participants list, written as source code, takes figure
      # number 1 before isodoc turns it into a table).
      # plateau is out: it restarts table and figure numbers in each
      # chapter ("Table 4-1"), which its profile does not, so kaleidl
      # printed "Table 4-3" for the first table of chapter 4.
      # Measured 2026-12-18 the same way, with no differences: iec itu un
      # cc (one sample) ribose cie jcgm. A flavor without an installed
      # profile keeps isodoc's numbers.
      # bipm, iho and ietf need the profiles that number subfigures,
      # per-clause assets and formulas as isodoc does (metanorma-bipm,
      # metanorma-iho and metanorma-ietf releases after 2026-12-18).
      KALEIDL_FLAVORS = %w[iso gb m3aawg ogc dsa elf enosema icc jis oiml
                           pdfa swf bsh iec itu un cc ribose cie jcgm
                           bipm iho ietf ieee].freeze

      # Flavors whose isodoc numbers only <figure> as figures: OGC narrows
      # isodoc's FIGURE_NO_CLASS (isodoc/ogc/xref.rb), and so does CIE
      # (isodoc/cie/xref.rb), so their source code blocks take no figure
      # number.
      FIGURE_ONLY_FLAVORS = %w[ogc cie].freeze

      # Flavors that leave a figure inside a table, note or example
      # unnumbered (isodoc labelled_ancestor in plateau's xref.rb).
      UNNUMBERED_BLOCK_FIGURE_FLAVORS = %w[plateau].freeze

      # Flavors whose isodoc gives a units note no number: ISO and those
      # built on it (metanorma-iso's iso/xref.rb). Others number it.
      UNNUMBERED_UNITS_NOTE_FLAVORS = %w[iso gb jis dsa elf enosema icc
                                         oiml iec cie jcgm].freeze

      module_function

      # Whether the flavor numbers a note of type units.
      def units_notes?(flavor)
        !UNNUMBERED_UNITS_NOTE_FLAVORS.include?(flavor.to_s)
      end

      # Whether the flavor numbers a source code block as a figure.
      def sourcecode_figures?(flavor)
        !FIGURE_ONLY_FLAVORS.include?(flavor.to_s)
      end

      # Whether the flavor numbers a figure inside a table, note or example.
      def figures_in_blocks?(flavor)
        !UNNUMBERED_BLOCK_FIGURE_FLAVORS.include?(flavor.to_s)
      end

      # Whether the flavor prints kaleidl's numbers.
      def kaleidl?(flavor)
        KALEIDL_FLAVORS.include?(flavor.to_s)
      end

      # The label-style profile of the flavor (or taste) that numbers this
      # document, or nil: the flavor's declaration in the flavor table
      # first — a flavor whose documents number differently (IHO's S-4
      # Part documents) selects the profile by the document, and every
      # output of the document gets the same answer — else the flavor's
      # profile on disk.
      #
      # A declaration is a profile path, or a composition
      # ({ extends:, overrides: }) that extends a base profile and
      # supersedes it with an overlay (ProfileComposition).
      def resolve(flavor, document: nil)
        name = flavor.to_s
        return nil unless /\A[a-z0-9][a-z0-9_-]*\z/.match?(name)

        declared_profile(name, document) || disk_profile(name)
      end

      # The flavor's profile as one file path, or nil when the flavor
      # declares none, declares a composition, or ships none.
      def path_for(flavor, document: nil)
        source = resolve(flavor, document: document)
        source.is_a?(String) ? source : nil
      end

      # Loads the profile a declaration names: a LADL profile file, or a
      # base profile extended and superseded by an overlay. A loaded
      # profile is returned as it is.
      def load(source)
        return source unless source.is_a?(String) || composition?(source)
        return compose(source) if composition?(source)

        Kaleidl.load_profile(source)
      end

      def composition?(source)
        source.is_a?(Hash) && key(source, :extends) && key(source, :overrides)
      end

      def disk_profile(name)
        [gem_profile(name), taste_profile(name), bundled_profile(name)]
          .find { |path| path && File.file?(path) }
      end

      def declared_profile(name, document)
        entry = Metanorma::Core::Flavors.find(name) or return nil

        entry.label_style_for(document)
      end

      # A composition names two profile files: the base it extends and
      # the overlay that supersedes it.
      def compose(source)
        base = key(source, :extends)
        overrides = key(source, :overrides)
        unless base.is_a?(String) && overrides.is_a?(String)
          raise ArgumentError,
                "a label-style composition extends profile files: #{source.inspect}"
        end

        ProfileComposition.new(base, overrides).apply
      end

      # A declaration's value under either key form: the flavor table
      # takes Ruby (symbols), a YAML configuration strings.
      def key(source, name)
        source[name] || source[name.to_s]
      end

      def gem_profile(name)
        dir = gem_dir("metanorma-#{name}") or return nil
        File.join(dir, "lib", "metanorma", name, "label_style.lml")
      end

      def taste_profile(name)
        dir = gem_dir("metanorma-taste") or return nil
        File.join(dir, "data", name, "#{name.tr('-', '_')}_label_style.lml")
      end

      def bundled_profile(name)
        File.join(BUNDLED_DIR, "#{name}_label_style.lml")
      end

      def gem_dir(gem_name)
        Metanorma::Core::GemDirs.dir(gem_name)
      end
    end
  end
end
