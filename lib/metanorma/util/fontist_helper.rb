require "fontist"
module Metanorma
  module Util
    class FontistHelper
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
          if agree then no_license_log
          else
            # Fontist.log_level = :info
            # Shutting up Fontist 2.0's verbose logging of installation locations
            Fontist.log_level = :fatal
          end
          Fontist::Manifest.from_hash(manifest).install(
            confirmation: agree ? "yes" : "no",
            no_progress: no_progress,
          ).to_hash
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
        def install_manifest_fonts(manifest, agree, continue, no_progress)
          manifest.each_with_object({}) do |(font, style), installed|
            entry = { font => style }
            response = install_fonts_safe(entry, agree, continue, no_progress)
            installed.merge!(response) if response.is_a?(Hash)
            verify_installed(entry)
          end
        end

        # Fontist raises MissingFontError for any manifest font that is not
        # installed locally, which is where a font the install leg could not
        # provide used to end the build. The font is dropped with a warning that
        # names the cause, and the render uses the fallback the stylesheet
        # names; --no-continue-without-fonts keeps the error fatal.
        def locate_manifest(manifest, continue_without_fonts)
          instance = Fontist::Manifest.from_hash(manifest, locations: true)
          instance&.to_hash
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
      end

      def self.install_fonts(processor, options)
        return unless validate_install_fonts(processor, options)

        @@updated_formulas_repo = false
        # The records explain this leg's own outcome to the locate leg, and
        # must not carry a previous compile's causes into this one.
        failures.clear
        manifest = if processor.respond_to?(:fonts_manifest) &&
            !processor.fonts_manifest.nil?
                     processor.fonts_manifest.dup
                   else
                     {}
                   end
        append_source_fonts(manifest, options)
        agree_to_terms, can_without_fonts, no_progress = validate_options(options)

        install_manifest_fonts(
          manifest, agree_to_terms, can_without_fonts, no_progress
        )
      end

      def self.has_custom_fonts?(processor, options, source_attributes)
        (install_fonts?(options) \
          && processor.respond_to?(:fonts_manifest) \
          && !processor.fonts_manifest.nil?) \
          || source_attributes[:fonts]
      end

      # A font the install leg could not provide must not stop the build: the
      # manifest is returned without it and the render uses the fallback the
      # stylesheet names. A caller that wants the error fatal passes false,
      # which is what --no-continue-without-fonts does.
      def self.location_manifest(processor, source_attributes,
                                 continue_without_fonts: nil)
        base = if processor.respond_to?(:fonts_manifest) &&
            !processor.fonts_manifest.nil?
                 processor.fonts_manifest.dup
               else
                 {}
               end

        return nil if base.empty? && !source_attributes[:fonts]

        locate_manifest(append_source_fonts(base, source_attributes),
                        continue_without_fonts.nil? || continue_without_fonts)
      end

      def self.append_source_fonts(manifest, source_attributes)
        source_attributes[:fonts]&.split(";")&.each { |f| manifest[f] = nil }
        manifest
      end

      def self.install_fonts?(options)
        options[:install_fonts].nil? || options[:install_fonts]
      end
    end
  end
end
