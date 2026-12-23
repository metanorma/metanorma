require "fontist"
module Metanorma
  module Util
    class FontistHelper
      # Fontist resolves an installed family's cuts to numeric weights from
      # this version on; 3.0.44 raised on every call.
      WEIGHTS_FOR_FONTIST_VERSION = Gem::Version.new("3.0.45")
      Ractor.make_shareable(WEIGHTS_FOR_FONTIST_VERSION)

      # A forced index rebuild rescans the installed fonts from this version
      # on; earlier versions reused an index younger than 60 seconds and
      # dropped the fonts installed since.
      INDEX_REBUILD_FOR_FONTIST_VERSION = Gem::Version.new("3.0.26")
      Ractor.make_shareable(INDEX_REBUILD_FOR_FONTIST_VERSION)

      # Fontist matches an installed family by its typographic (preferred)
      # family name from this version on; the Google Fira Code variable font
      # is named "Fira Code Light" and carries "Fira Code" only as its
      # preferred family.
      PREFERRED_FAMILY_FOR_FONTIST_VERSION = Gem::Version.new("3.0.48")
      Ractor.make_shareable(PREFERRED_FAMILY_FOR_FONTIST_VERSION)

      # On a fontist that predates preferred-family matching, the formula
      # fontist picks for such a family can be the Google variable formula,
      # whose file never resolves the family name. Route these families to
      # the static formula that ships files named for the family itself.
      STATIC_FORMULAS_FOR_FAMILY = {
        "fira code" => "fira_code",
      }.freeze
      Ractor.make_shareable(STATIC_FORMULAS_FOR_FAMILY)

      # A fonts_manifest outside the grammar (nil | Array<Integer> per family).
      # Its own class, and raised before either leg reaches fontist, because
      # the legs rescue StandardError for fontist's own failures when the
      # reader asked to continue without fonts (metanorma#788): a malformed
      # declaration is the flavor's mistake and must not pass for one of those
      # and leave the render without a font manifest.
      class ManifestError < ArgumentError; end

      class << self
        private

        def validate_options(options)
          agree_to_terms = options[:agree_to_terms] || false
          continue_without_fonts = options[:continue_without_fonts] || false
          no_progress = !options[:progress]

          [agree_to_terms, continue_without_fonts, no_progress]
        end

        def validate_install_fonts(processor, options)
          unless install_fonts?(options)
            Util.log("[fontist] Skip font installation because " \
                     "--no-install-fonts argument passed", :debug)
            return false
          end
          unless has_custom_fonts?(processor, options, options)
            Util.log("[fontist] Skip font installation because " \
                     "fonts_manifest is missing", :debug)
            return false
          end
          true
        end

        def install_fonts_safe(manifest, agree, continue, no_progress)
          fontist_install(manifest, agree, no_progress)
        rescue Fontist::Errors::LicensingError
          # The refusal is recorded so that the verification and the locate leg
          # name it, instead of reporting the font as never provided.
          record_failure(manifest.keys.first, "its licence was refused")
          license_error_log(agree, continue)
        rescue Fontist::Errors::FormulaIndexNotFoundError
          fontist_update_repo(manifest, agree, continue, no_progress)
        rescue StandardError => e
          # Any other failure of the install is the font's own. The leg
          # installs one font per call, so the font is the manifest's entry:
          # the error classes do not all carry it (SizeLimitError has no
          # reader, FontError's can be nil), and a formula that does not load
          # comes back from fontist's index as nil and fails inside fontist
          # with a bare NoMethodError. Left alone, each used to end the build
          # with a raw trace from fontist.
          font = manifest.keys.first
          record_failure(font, cause_of(e))
          log_font_unavailable(font, "could not be installed")
        end

        def fontist_install(manifest, agree, no_progress)
          if (formula = static_formula_for(manifest.keys.first))
            return install_static_formula(formula, agree, no_progress)
          end

          prepare_fontist_logging(agree)
          confirmation = agree ? "yes" : "no"
          install_weights(manifest, confirmation, no_progress)
          Fontist::Manifest.from_hash(manifest).install(
            confirmation: confirmation,
            no_progress: no_progress,
          ).to_hash
        end

        def prepare_fontist_logging(agree)
          if agree then no_license_log
          else
            # Fontist.log_level = :info
            # Shutting up Fontist 2.0's verbose logging of installation locations
            Fontist.log_level = :fatal
          end
        end

        # A whole formula installed by its key, as the fontist CLI's
        # --formula does: the family name would pick the variable Google
        # formula on a fontist that cannot match preferred families.
        def install_static_formula(formula, agree, no_progress)
          prepare_fontist_logging(agree)
          confirmation = agree ? "yes" : "no"
          Fontist::Font.install(formula, formula: true,
                                confirmation: confirmation,
                                no_progress: no_progress)
        end

        def static_formula_for(font)
          return if preferred_family_matching?

          STATIC_FORMULAS_FOR_FAMILY[font.to_s.downcase]
        end

        def preferred_family_matching?
          Gem::Version.new(Fontist::VERSION) >=
            PREFERRED_FAMILY_FOR_FONTIST_VERSION &&
            defined?(Fontist::SystemFont) &&
            Fontist::SystemFont.respond_to?(:typographic_family_cuts)
        end

        # The installed-font family index is a snapshot read from
        # fontist_index.default_family.yml; a font installed by this process
        # is invisible to the family lookup that verifies and locates it
        # until the index is refreshed.
        def refresh_fontist_index
          reset_fontist_scan_caches
          index = fontist_installed_index
          return unless index

          if forced_rebuild_rescans? && index.respond_to?(:rebuild)
            index.rebuild(verbose: false)
          else
            update_fontist_collection(index)
          end
        rescue StandardError => e
          Util.log("[fontist] The font index could not be refreshed " \
                   "(#{cause_of(e)}); fonts installed in this run may " \
                   "not resolve.", :debug)
        end

        def forced_rebuild_rescans?
          Gem::Version.new(Fontist::VERSION) >=
            INDEX_REBUILD_FOR_FONTIST_VERSION
        end

        # An older fontist's forced rebuild serves a recently written index
        # as is; rescan the in-process collection directly instead.
        def update_fontist_collection(index)
          return unless index.respond_to?(:collection)

          collection = index.collection
          return unless collection.respond_to?(:update)

          collection.update
        end

        def fontist_installed_index
          return unless defined?(Fontist::Indexes) &&
            defined?(Fontist::Indexes::FontistIndex) &&
            Fontist::Indexes::FontistIndex.respond_to?(:instance)

          Fontist::Indexes::FontistIndex.instance
        end

        def reset_fontist_scan_caches
          return unless defined?(Fontist::SystemFont)

          if Fontist::SystemFont.respond_to?(:reset_font_paths_cache)
            Fontist::SystemFont.reset_font_paths_cache
          elsif Fontist::SystemFont.respond_to?(:reset_fontist_font_paths_cache)
            Fontist::SystemFont.reset_fontist_font_paths_cache
          end
          return unless Fontist::SystemFont.respond_to?(:reset_find_styles_cache)

          Fontist::SystemFont.reset_find_styles_cache
        end

        # A weights declaration is read by Font.install. The manifest built
        # from the request is a response whose fonts carry none of its
        # options, so an install through it asks for the family's default
        # set and a cut the family ships as its own named instance never
        # arrives.
        def install_weights(manifest, confirmation, no_progress)
          manifest.each do |font, request|
            next unless request.is_a?(Hash) && request["weights"]

            Fontist::Font.install(font, weights: request["weights"],
                                  confirmation: confirmation,
                                  no_progress: no_progress)
            install_cut_families(font, request["weights"], confirmation,
                                 no_progress)
          end
        end

        # The words a formula gives the family of a cut it ships on its own
        CUT_NAMES = {
          100 => %w[Thin Hairline],
          200 => ["ExtraLight", "Extra Light"],
          300 => ["Light"],
          400 => ["Regular"],
          500 => ["Medium"],
          600 => ["SemiBold", "Semi Bold", "DemiBold", "Demi Bold"],
          700 => ["Bold"],
          800 => ["ExtraBold", "Extra Bold"],
          900 => ["Black", "Heavy"],
        }.freeze

        # A formula that declares no weight for a cut cannot serve it by
        # weight: it ships the cut as its own family ("Lato Light",
        # "Nacelle SemiBold"), and that is how the tastes provisioned it
        # before they declared weights. A declared weight the request left
        # unreached asks for that family, and the cut joins the family's
        # locate through its typographic family. A family the formula names
        # differently for that cut stays unreached, and the locate leg names
        # the nearest weight as it does for any missing cut.
        def install_cut_families(font, weights, confirmation, no_progress)
          reached = cut_weights(font).map { |cut| cut[:weight] }
          (weights - reached).each do |weight|
            CUT_NAMES.fetch(weight, []).each do |word|
              begin
                Fontist::Font.install("#{font} #{word}",
                                      confirmation: confirmation,
                                      no_progress: no_progress)
                break
              rescue Fontist::Errors::UnsupportedFontError
                next
              end
            end
          end
        end

        def license_error_log(agree_to_terms, continue_without_fonts)
          if agree_to_terms || continue_without_fonts
            Util.log(
              "[fontist] A font licence was refused, so that font is skipped. " \
              "--agree-to-terms accepts the licences, and " \
              "--continue-without-fonts proceeds without the font.",
              :warning,
            )
          else
            Util.log("[fontist] Aborting without proper fonts installed, " \
                     "make sure that you have set option --agree-to-terms",
                     :fatal)
          end
        end

        def no_license_log
          Util.log(
            "[fontist] Font licenses are not shown with --agree-to-terms option.",
            :info,
          )
        end

        def fontist_update_repo(manifest, agree, continue, no_progress)
          if @@updated_formulas_repo
            Util.log(
              "[fontist] Bug: formula index not found after 'fontist update'",
              :fatal,
            )
          end
          Util.log("[fontist] Missing formula index. Fetching it...", :debug)
          Fontist::Formula.update_formulas_repo
          @@updated_formulas_repo = true
          install_fonts_safe(manifest, agree, continue, no_progress)
        end

        # Why each font is unavailable, recorded by the install leg so that the
        # locate leg names the cause of an absence instead of reporting a bare
        # "missing" when the render reaches for the font.
        def failures
          @failures ||= {}
        end

        def record_failure(font, cause)
          failures[font] = cause
        end

        def cause_of_failure(font)
          failures.fetch(font, "it was not installed")
        end

        # Fontist's error classes differ between the versions the toolchains
        # bundle, so they are matched by name rather than referenced.
        def cause_of(error)
          name = error.class.name
          if download_error?(name)
            return "its download failed: #{error.message}"
          end

          static_causes.fetch(name) do
            "#{name.split('::').last}: #{error.message}"
          end
        end

        def download_error?(name)
          %w(Fontist::Errors::InvalidResourceError
             Fontist::Errors::TimeoutError).include?(name)
        end

        def static_causes
          unsupported = "Fontist::Errors::UnsupportedFontError"
          size_limit = "Fontist::Errors::SizeLimitError"

          {
            unsupported => "no fontist formula provides it",
            size_limit => "its formula exceeds the size limit fontist accepts",
          }
        end

        def log_font_unavailable(font, outcome)
          Util.log("[fontist] '#{font}' #{outcome} " \
                   "(#{cause_of_failure(font)}). The render uses the " \
                   "fallback the stylesheet names; pass " \
                   "--no-continue-without-fonts to make it fatal.",
                   :warning)
        end

        # The verification is the lookup the render itself performs, so a font
        # that would have stopped the render is caught here, where the cause of
        # its absence is still known. A font that arrives later clears its
        # record, and a font the install leg already reported is not reported
        # twice.
        def verify_installed(entry)
          font = entry.keys.first
          Fontist::Manifest.from_hash(entry, locations: true)
          failures.delete(font)
        rescue Fontist::Errors::MissingFontError
          return if failures.key?(font)

          record_failure(font, "fontist reported the install as complete " \
                               "but did not provide the font")
          log_font_unavailable(font, "could not be installed")
        rescue StandardError => e
          return if failures.key?(font)

          record_failure(font, cause_of(e))
          log_font_unavailable(font, "could not be verified")
        end

        # One font that cannot be provided must not cost the build the other
        # fonts of the manifest, so each font installs on its own and its
        # outcome is verified separately. Fontist returns from an install whose
        # download failed without raising, which is how a manifest font used to
        # travel undetected as far as the render and stop the build there.
        # The installed-font index is refreshed after the installs so that the
        # verification and locate legs see the fonts this process installed.
        def install_manifest_fonts(manifest, agree, continue, no_progress)
          entries = manifest.map do |font, style|
            { font => fontist_request(style) }
          end
          installed = entries.each_with_object({}) do |entry, result|
            response = install_fonts_safe(entry, agree, continue, no_progress)
            result.merge!(response) if response.is_a?(Hash)
          end
          refresh_fontist_index
          entries.each { |entry| verify_installed(entry) }
          installed
        end

        # The fonts_manifest grammar: a family maps to nil, its default set,
        # or to the array of weights the flavor needs. A style name or an
        # array of style names is what fontist reads directly and passes
        # through untouched, so an existing declaration keeps its meaning; an
        # array mixing weights and style names is neither and is refused.
        def weights_of(value)
          return nil unless value.is_a?(Array)

          weights = value.grep(Integer)
          unless weights.empty? || weights.size == value.size
            raise ManifestError,
                  "fonts_manifest: #{value.inspect} mixes font weights and " \
                  "style names; declare nil or an array of weights"
          end
          weights.empty? ? nil : weights
        end

        # The grammar as a precondition of both legs, checked on the whole
        # manifest before any fontist call, hence outside every rescue.
        def validated(manifest)
          manifest.each_value { |value| weights_of(value) }
          manifest
        end

        # What the install leg asks fontist for: a weights declaration is the
        # request itself where fontist reads one, and otherwise installs the
        # family's default set. Anything else is a style name fontist reads.
        def fontist_request(value)
          weights = weights_of(value)
          return value unless weights
          return nil unless weights_request_supported?

          { "weights" => weights }
        end

        def weights_request_supported?
          defined?(Fontist::Manifest::FONT_OPTIONS) &&
            Fontist::Manifest::FONT_OPTIONS.include?("weights")
        end

        # What the locate leg asks fontist for, family by family: the whole
        # family, whose cuts on disk the weights declaration then selects
        # among. Fontist reads an array as a list of style names.
        def fontist_styles(manifest)
          manifest.transform_values { |value| weights_of(value) ? nil : value }
        end

        # What the flavor's stylesheets need, as its processor declares it.
        def flavour_fonts(processor)
          return {} unless processor.respond_to?(:fonts_manifest)

          processor.fonts_manifest.to_h
        end

        # What the active taste's stylesheets need: the fonts-manifest of its
        # config, which wins over the flavor's entry for a family both declare.
        def taste_fonts(taste)
          return {} unless taste && defined?(Metanorma::TasteRegister) &&
            Metanorma::TasteRegister.respond_to?(:fonts_manifest)

          Metanorma::TasteRegister.fonts_manifest(taste)
        end

        # What the render needs before the document's own additions: the
        # flavor's declaration overlaid with the taste's.
        def declared_fonts(processor, taste)
          flavour_fonts(processor).merge(taste_fonts(taste))
        end

        # Fontist raises MissingFontError for any manifest font that is not
        # installed locally, which is where a font the install leg could not
        # provide used to end the build. The font is dropped with a warning that
        # names the cause, and the render uses the fallback the stylesheet
        # names; --no-continue-without-fonts keeps the error fatal.
        def locate_manifest(manifest, continue_without_fonts)
          instance = Fontist::Manifest.from_hash(fontist_styles(manifest),
                                                 locations: true)
          resolve_weights(instance&.to_hash, manifest)
        rescue Fontist::Errors::MissingFontError => e
          raise unless continue_without_fonts

          log_font_unavailable(e.font, "is not available")
          rest = manifest.reject { |name, _| name == e.font }
          rest.empty? ? {} : locate_manifest(rest, continue_without_fonts)
        rescue StandardError => e
          # A lookup that fails inside fontist, as one does for a formula
          # that does not load, names no single font: the render proceeds
          # without a font manifest, on the fallbacks the stylesheet names.
          raise unless continue_without_fonts

          Util.log("[fontist] The font lookup failed (#{cause_of(e)}). The " \
                   "render proceeds without a font manifest; pass " \
                   "--no-continue-without-fonts to make it fatal.",
                   :warning)
          nil
        end

        # Narrows each located family to the cuts its weights declaration
        # asks for, every cut carrying its resolved weight for the renderer.
        # The family is located whole as before, since fontist weighs the cuts
        # that are on disk and the declaration selects among them. With a
        # fontist that cannot weigh cuts, or for a family fontist weighed not
        # at all, the manifest is handed over exactly as before.
        def resolve_weights(located, manifest)
          return located if located.nil? || !weights_resolution_supported?

          declared = weights_declarations(manifest)
          return located if declared.empty?

          Fontist::Manifest.with_performance_optimizations do
            located.merge(resolve_families(located, declared))
          end
        end

        # A declared family the locate leg dropped stays dropped.
        def resolve_families(located, declared)
          declared.filter_map do |family, weights|
            styles = located[family] or next
            [family, weighted_styles(family, styles, weights)]
          end.to_h
        end

        def weights_declarations(manifest)
          manifest.select { |_, value| weights_of(value) }
        end

        def weighted_styles(family, styles, weights)
          cuts = located_cuts(styles) || Fontist::Font.weights_for(family)
          by_style = weights_by_style(cuts)
          variable_paths = variable_font_paths(family)
          if by_style.values.flatten.empty?
            instances = instantiated_styles(weights, variable_paths)
            return instances || unweighed_styles(family, styles, weights)
          end

          weights.each_with_object({}) do |weight, kept|
            kept.merge!(styles_at_weight(family, weight, styles, by_style,
                                         cuts, variable_paths))
          end
        end

        # The cuts serving one declared weight: the located static cuts at
        # that weight; failing that, the weight instanced from the family's
        # installed variable font when one can reach it; failing that, the
        # nearest cut by the CSS rule.
        def styles_at_weight(family, weight, styles, by_style, cuts,
                             variable_paths)
          if by_style.values.flatten.include?(weight)
            static = static_styles(cuts_at(styles, by_style, weight),
                                   variable_paths)
            return static unless static.empty?
          end

          instances = instantiated_styles([weight], variable_paths)
          instances ||
            cuts_at(styles, by_style,
                    nearest_weight(family, weight, cuts))
        end

        # A variable font is not a cut a renderer can use: an entry that
        # resolves only to the variable file is dropped from the static
        # selection, so the weight is instanced instead.
        def static_styles(styles, variable_paths)
          return styles if variable_paths.empty?

          styles.reject do |_, entry|
            paths = Array(entry["paths"]).map(&:to_s)
            !paths.empty? && paths.all? { |path| variable_paths.include?(path) }
          end
        end

        # A family whose installed source is a variable font materializes a
        # declared weight through fontist's instance operation — the engine
        # behind `fontist install --instance` — and the instanced file,
        # named for its weight's instance, joins the manifest at that weight.
        # A weight the variable file cannot reach (outside its axis range)
        # stays uninstanced and falls through to the nearest-weight rule.
        def instantiated_styles(weights, sources)
          return nil if sources.empty? || !font_instancing_supported?

          styles = weights.each_with_object({}) do |weight, kept|
            sources.each do |source|
              entry = instance_at_weight(source, weight)
              merge_instance(kept, entry) if entry
            end
          end
          styles.empty? ? nil : styles
        end

        def merge_instance(styles, entry)
          entry.each do |label, value|
            if styles[label]
              styles[label] = styles[label].merge(
                "paths" => Array(styles[label]["paths"]) |
                  Array(value["paths"]),
              )
            else
              styles[label] = value
            end
          end
        end

        def instance_at_weight(source, weight)
          coordinates = { "wght" => weight }
          instance = File.join(
            File.dirname(source),
            Fontist::FontOperations::Instance.file_name(File.basename(source),
                                                        coordinates),
          )
          unless File.exist?(instance) && File.size(instance).positive?
            Fontist::FontOperations::Instance.call(source, instance,
                                                   coordinates: coordinates)
          end
          instance_entry(instance, weight)
        rescue StandardError => e
          Util.log("[fontist] '#{File.basename(source)}' could not be " \
                   "instanced at weight #{weight} (#{cause_of(e)})", :debug)
          nil
        end

        # The instanced file names itself after the named instance it
        # materialized ("Source Sans 3 Medium" / "Medium"), as the locate
        # leg labels the static cuts of the same family.
        def instance_entry(path, weight)
          label, full_name = instance_names(path, weight)
          { label => { "full_name" => full_name, "weight" => weight,
                       "paths" => [path] } }
        end

        def instance_names(path, weight)
          file = Fontist::FontFile.from_path(path)
          family = attribute_string(file, :family)
          subfamily = attribute_string(file, :subfamily)
          preferred_family = attribute_string(file, :preferred_family_name)
          preferred_sub = attribute_string(file, :preferred_subfamily_name)
          full_name = attribute_string(file, :full_name)
          folded = !preferred_family.empty? &&
            !preferred_family.casecmp?(family)
          label = if folded && !preferred_sub.empty?
                    preferred_sub
                  else
                    [subfamily, preferred_sub].find { |s| !s.empty? } ||
                      weight.to_s
                  end
          full_name = "#{family} #{label}".strip if full_name.empty?
          [label, full_name]
        rescue StandardError
          label = weight.to_s
          [label, label]
        end

        def attribute_string(object, name)
          return "" unless object.respond_to?(name)

          object.public_send(name).to_s
        end

        # The installed variable font files of a family, from fontist's
        # index (named instances are indexed individually, fontist#532).
        def variable_font_paths(family)
          return [] unless defined?(Fontist::SystemFont)

          variable_font_entries(family).filter_map do |entry|
            next unless variable_font_entry?(entry)
            next unless entry.respond_to?(:path) && entry.path

            entry.path.to_s
          end.uniq
        end

        def variable_font_entries(family)
          system_font = Fontist::SystemFont
          entries = []
          if system_font.respond_to?(:find_styles)
            entries.concat(Array(system_font.find_styles(family)))
          end
          if system_font.respond_to?(:typographic_family_cuts)
            entries.concat(Array(system_font.typographic_family_cuts(family)))
          end
          if system_font.respond_to?(:sibling_family_cuts)
            entries.concat(Array(system_font.sibling_family_cuts(family)))
          end
          entries
        rescue StandardError
          []
        end

        def variable_font_entry?(entry)
          return entry.variable_font if entry.respond_to?(:variable_font)
          return false unless defined?(Fontist::FontFile) &&
            Fontist::FontFile.respond_to?(:from_path) && entry.respond_to?(:path)

          Fontist::FontFile.from_path(entry.path).variable
        rescue StandardError
          false
        end

        # Fontist's instance operation (fontist#530) is the named-instance
        # selection behind `fontist install --instance`; older fontist has
        # no such operation, and the nearest-weight resolution stands alone.
        def font_instancing_supported?
          defined?(Fontist::FontOperations::Instance) &&
            Fontist::FontOperations::Instance.respond_to?(:call) &&
            Fontist::FontOperations::Instance.respond_to?(:file_name) &&
            defined?(Fontist::FontFile)
        end

        # The installed cuts of one family, weighed as the locate leg
        # weighs them: a family not installed yet, or an older fontist, is
        # asked through Fontist::Font.weights_for.
        def cut_weights(font)
          located_cuts(located_styles(font)) ||
            Fontist::Font.weights_for(font)
        end

        def located_styles(font)
          Fontist::Manifest.from_hash({ font => nil },
                                      locations: true).to_hash[font]
        rescue Fontist::Errors::MissingFontError
          nil
        end

        # The locate response's cuts: from fontist 3.0.46 it carries the
        # weight of the cut it returns, one static cut per style (the set
        # the render uses, fontist#597), and the declaration narrows by
        # those. A response without weights names an older fontist, asked
        # for the family's cuts instead.
        def located_cuts(styles)
          return nil unless styles

          cuts = styles.filter_map do |style, entry|
            weight = entry["weight"]
            { style: style, weight: weight } if weight.is_a?(Integer)
          end
          cuts.empty? ? nil : cuts
        end

        # The weights of each style's cuts, a style grouping several files
        # (a variable font beside its static instance, say) that need not
        # agree on the weight.
        def weights_by_style(cuts)
          cuts.group_by { |cut| cut[:style] }.transform_values do |group|
            group.filter_map { |cut| cut[:weight] }
          end
        end

        # The located entries with a cut at +weight+, each carrying it: the
        # style stays when any of its cuts sits at the resolved weight.
        def cuts_at(styles, by_style, weight)
          styles.select { |style, _| by_style[style].to_a.include?(weight) }
            .transform_values { |entry| entry.merge("weight" => weight) }
        end

        # A family fontist weighed not at all: its declaration cannot select
        # anything, so it is handed over whole as before, and said so.
        def unweighed_styles(family, styles, weights)
          Util.log("[fontist] '#{family}' declares weights #{weights} but " \
                   "fontist could not weigh its installed fonts; the whole " \
                   "family is handed over", :warning)
          styles
        end

        # The cut serving one declared weight: the exact one, else the nearest
        # by the CSS rule, with the substitution named.
        def nearest_weight(family, weight, cuts)
          nearest = FontWeights.match(cuts, weight)
          if nearest && nearest != weight
            Util.log("[fontist] '#{family}' has no #{weight} cut among its " \
                     "installed fonts; the render uses its #{nearest} cut, " \
                     "the nearest by the CSS font matching rule", :warning)
          end
          nearest
        end

        def weights_resolution_supported?
          Gem::Version.new(Fontist::VERSION) >= WEIGHTS_FOR_FONTIST_VERSION
        end
      end

      def self.install_fonts(processor, options, taste: options[:supplied_type])
        return unless validate_install_fonts(processor, options)

        @@updated_formulas_repo = false
        # The records explain this leg's own outcome to the locate leg, and
        # must not carry a previous compile's causes into this one.
        failures.clear
        fonts = declared_fonts(processor, taste)
        manifest = validated(append_source_fonts(fonts, options))
        agree_to_terms, can_without_fonts, no_progress = validate_options(options)

        install_manifest_fonts(
          manifest, agree_to_terms, can_without_fonts, no_progress
        )
      end

      def self.has_custom_fonts?(processor, options, source_attributes,
                                 taste: nil)
        taste = source_attributes[:supplied_type] if taste.nil?
        (install_fonts?(options) \
          && processor.respond_to?(:fonts_manifest) \
          && !processor.fonts_manifest.nil?) \
          || taste_fonts(taste).any? \
          || source_attributes[:fonts]
      end

      # A font the install leg could not provide must not stop the build: the
      # manifest is returned without it and the render uses the fallback the
      # stylesheet names. A caller that wants the error fatal passes false,
      # which is what --no-continue-without-fonts does.
      def self.location_manifest(processor, source_attributes,
                                 taste: source_attributes[:supplied_type],
                                 continue_without_fonts: nil)
        base = declared_fonts(processor, taste)

        return nil if base.empty? && !source_attributes[:fonts]

        manifest = validated(append_source_fonts(base, source_attributes))
        locate_manifest(manifest,
                        continue_without_fonts.nil? || continue_without_fonts)
      end

      SOURCE_FONT = /\A\s*(?<name>.+?)\s*
                      (?:\[\s*(?<weights>\d+(?:\s*,\s*\d+)*)\s*\])?\s*\z/x.freeze

      # The document's own `:fonts:`: a `;`-separated list of families, each
      # for its default set, or for the cuts the document asks of it in
      # brackets ("Source Sans 3[600,800]") — the weights of a figure or a
      # stylesheet that the family's default set lacks
      def self.append_source_fonts(manifest, source_attributes)
        source_attributes[:fonts]&.split(";")&.each do |entry|
          name, weights = parse_source_font(entry)
          next if name.empty?

          manifest[name] = merge_source_font(manifest[name], weights)
        end
        manifest
      end

      def self.parse_source_font(entry)
        m = SOURCE_FONT.match(entry.to_s) or return ["", nil]

        [m[:name], m[:weights]&.split(/\s*,\s*/)&.map(&:to_i)]
      end

      # An entry's weights add to what the flavor and the taste declare for
      # the family; an entry without weights leaves their declaration
      def self.merge_source_font(declared, weights)
        return declared if weights.nil?
        return weights unless weights_of(declared)

        (weights_of(declared) | weights).sort
      end

      def self.install_fonts?(options)
        options[:install_fonts].nil? || options[:install_fonts]
      end
    end
  end
end
