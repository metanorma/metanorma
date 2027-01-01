# frozen_string_literal: true

module Metanorma
  module Utils
    # The standalone metanorma-utils gem has been absorbed into the
    # consolidated metanorma gem. A flavor that still requires
    # "metanorma-utils" can resolve the archived legacy gem instead of this
    # gem's compatibility entry point (lib/metanorma-utils.rb) when the legacy
    # gem's lib directory precedes ours on the load path. Loading those files
    # reopens Metanorma::Utils::Log and replaces Log#add (dropping Diagnostic
    # recording) and the UUID helpers (metanorma#2165).
    #
    # Mark every file of a legacy metanorma-utils lib directory as already
    # loaded so the require is a no-op and the core implementations stay in
    # place.
    module LegacyGuard
      WARNING = "[DEPRECATION] metanorma-utils is now part of the metanorma " \
                "gem; its legacy files are ignored. Remove metanorma-utils " \
                "from your Gemfile."

      class << self
        def install!
          return if @installed

          @installed = true
          dirs = legacy_lib_dirs
          return if dirs.empty?

          dirs.each { |dir| mark_loaded(dir) }
          Kernel.warn(WARNING)
        end

        private

        def legacy_lib_dirs
          dirs = load_path_dirs + activated_spec_dirs
          dirs.map { |dir| File.expand_path(dir) }.uniq
            .reject { |dir| core_lib_dir?(dir) }
        end

        # Any load path entry that ships a top-level metanorma-utils.rb and
        # is not this gem's lib directory is a legacy metanorma-utils lib
        # directory (a bundled gem, a vendored copy, or a path gem).
        def load_path_dirs
          $LOAD_PATH.filter_map do |dir|
            expanded = File.expand_path(dir.to_s)
            expanded if File.file?(File.join(expanded, "metanorma-utils.rb"))
          end
        rescue StandardError
          []
        end

        # Covers a legacy gem activated without its lib on the load path at
        # the moment the core loads.
        def activated_spec_dirs
          spec = Gem.loaded_specs["metanorma-utils"]
          spec ? [File.join(spec.full_gem_path, "lib")] : []
        rescue StandardError
          []
        end

        # This gem's lib directory also has metanorma-utils.rb (the
        # compatibility entry point) but is the one place it must load.
        def core_lib_dir?(dir)
          dir == core_lib_dir ||
            File.file?(File.join(dir, "metanorma", "utils.rb"))
        end

        def core_lib_dir
          File.expand_path("../..", __dir__)
        end

        def mark_loaded(dir)
          Dir.glob(File.join(dir, "**", "*.rb")).each do |file|
            feature = File.expand_path(file)
            add_feature(feature)
            real = File.realpath(feature) if File.exist?(feature)
            add_feature(real) if real
          end
        end

        def add_feature(feature)
          $LOADED_FEATURES << feature unless $LOADED_FEATURES.include?(feature)
        end
      end
    end
  end
end
