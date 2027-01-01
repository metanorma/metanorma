# frozen_string_literal: true

module Metanorma
  module Html
    # Where each flavor's LADL numbering profile lives, and whether the
    # HTML engine prints kaleidl's numbers for that flavor.
    #
    # Profiles come from their owners: the flavor gem's
    # lib/metanorma/<flavor>/label_style.lml, or the taste's
    # data/<taste>/<taste>_label_style.lml in metanorma-taste. A flavor
    # that ships in this gem (generic) keeps its profile in
    # lib/metanorma/<flavor> here. ISO ships no profile in its gem yet,
    # so this gem carries the ISO/IEC profile (from
    # metanorma/ladl-profiles) until it does.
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
      # Measured 2026-12-30 the same way, with no differences: generic.
      KALEIDL_FLAVORS = %w[iso gb m3aawg ogc dsa elf enosema icc jis oiml
                           pdfa swf bsh iec itu un cc ribose cie jcgm
                           bipm iho ietf ieee generic].freeze

      # Tastes that keep isodoc's numbers although their base flavor prints
      # kaleidl's. The csa profile letters subfigures ("Figure 1 a)") where
      # isodoc numbers them ("Figure 1-1").
      ISODOC_NUMBERED_TASTES = %w[csa].freeze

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

      # Flavors that number a clause holding paragraphs and no subclauses
      # from one running paragraph sequence (isodoc un/xref.rb).
      RUNNING_PARAGRAPH_FLAVORS = %w[un].freeze

      # Flavors that number every admonition as a box (isodoc un/xref.rb).
      BOX_FLAVORS = %w[un].freeze

      module_function

      def paragraph_and_box_options(flavor)
        { running_paragraphs: running_paragraphs?(flavor),
          boxes: boxes?(flavor) }
      end

      # Whether the flavor numbers leaf clauses as running paragraphs.
      def running_paragraphs?(flavor)
        RUNNING_PARAGRAPH_FLAVORS.include?(flavor.to_s)
      end

      # Whether the flavor numbers admonitions as boxes.
      def boxes?(flavor)
        BOX_FLAVORS.include?(flavor.to_s)
      end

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

      # Whether the taste is numbered by its own entry in the lists above,
      # not by its base flavor's.
      def own_numbering?(taste)
        kaleidl?(taste) || ISODOC_NUMBERED_TASTES.include?(taste.to_s)
      end

      # The path of the flavor's (or taste's) profile, or nil.
      def path_for(flavor)
        name = flavor.to_s
        return nil unless /\A[a-z0-9][a-z0-9_-]*\z/.match?(name)

        # The released UN gem still ships the ISO clause sequences and
        # lacks the paragraph and box labellers.
        return bundled_profile(name) if name == "un"

        [gem_profile(name), taste_profile(name), own_profile(name),
         bundled_profile(name)]
          .find { |path| path && File.file?(path) }
      end

      def gem_profile(name)
        dir = gem_dir("metanorma-#{name}") or return nil
        File.join(dir, "lib", "metanorma", name, "label_style.lml")
      end

      def taste_profile(name)
        dir = gem_dir("metanorma-taste") or return nil
        File.join(dir, "data", name, "#{name.tr('-', '_')}_label_style.lml")
      end

      def own_profile(name)
        File.expand_path("../#{name}/label_style.lml", __dir__)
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
