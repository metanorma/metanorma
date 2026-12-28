# frozen_string_literal: true

require "digest"

module Metanorma
  module Document
    module Collection
      # Resolves RenderingConfiguration profile entries of kind site or theme
      # to typed profile data. Sources are either a taste data package
      # (`metanorma-taste` with options taste/file), a flavor's own data
      # package (`flavor` with options flavor/file — the flavor gem's
      # data/<flavor>/ directory) or an explicit local file. Resolution
      # enforces path containment, rejects non-data profile files and
      # collects referenced profile assets. Profiles without a source
      # remain reference-only metadata.
      class ProfileResolver
        RESOLVABLE_KINDS = %w[site theme pdf].freeze
        TASTE_SOURCE = "metanorma-taste"
        FLAVOR_SOURCE = "flavor"
        LOCAL_SOURCES = %w[local file path pdf].freeze
        XSLT_STYLESHEET = /<(?:\w+:)?(?:stylesheet|transform)\b/
        EXTERNAL_SCHEME = %r{\A[a-z][a-z0-9+.-]*://}i
        TASTE_NAME = /\A[A-Za-z0-9][A-Za-z0-9._-]*\z/
        MEDIA_TYPES = {
          ".css" => "text/css",
          ".svg" => "image/svg+xml",
          ".png" => "image/png",
          ".jpg" => "image/jpeg",
          ".jpeg" => "image/jpeg",
          ".gif" => "image/gif",
          ".webp" => "image/webp",
          ".woff" => "font/woff",
          ".woff2" => "font/woff2",
          ".ttf" => "font/ttf",
          ".json" => "application/json",
        }.freeze

        # Result of resolving one profile reference.
        class Resolution
          attr_reader :name, :kind, :reference, :site_profile, :theme_profile,
                      :pdf_profile, :assets, :path, :checksum, :diagnostics

          def initialize(attributes = {})
            @name = attributes[:name]
            @kind = attributes[:kind]
            @reference = attributes[:reference]
            @site_profile = attributes[:site_profile]
            @theme_profile = attributes[:theme_profile]
            @pdf_profile = attributes[:pdf_profile]
            @assets = attributes[:assets] || []
            @path = attributes[:path]
            @checksum = attributes[:checksum]
            @diagnostics = attributes[:diagnostics] || []
          end

          def profile
            site_profile || theme_profile || pdf_profile
          end

          def valid?
            diagnostics.none?(&:error?)
          end

          def errors
            diagnostics.select(&:error?)
          end

          def warnings
            diagnostics.select(&:warning?)
          end

          def error_codes
            errors.map(&:code)
          end
        end

        def initialize(configuration: nil, profiles: nil, root: nil,
                       config_root: nil, taste_directories: {})
          @configuration = configuration
          @profiles = profiles || configuration&.profiles || []
          @root = root
          @config_root = config_root
          @taste_directories = (taste_directories || {}).each_with_object({}) do |(key, value), map|
            map[key.to_s] = value.to_s
          end
        end

        attr_reader :profiles

        def resolve_all
          profiles.to_h do |reference|
            [reference.name.to_s, resolve(reference)]
          end
        end

        def resolve(reference)
          return empty_resolution(reference) if reference.nil?

          kind = resolution_kind(reference)
          return empty_resolution(reference, kind: reference.kind) if kind.nil?

          options = stringify_options(reference.options)
          source = effective_source(reference, options)
          return empty_resolution(reference, kind: kind) if source.empty?

          diagnostics = []
          path = resolve_source_path(
            source, kind, options, reference, diagnostics
          )
          if path.nil?
            return resolution(reference, kind,
                              { diagnostics: diagnostics })
          end

          if kind == "pdf"
            load_pdf_profile(reference, path, source, diagnostics)
          else
            load_resolved_profile(
              reference, kind, path, diagnostics
            )
          end
        end

        private

        def empty_resolution(reference, kind: nil)
          Resolution.new(
            {
              name: reference&.name.to_s,
              kind: kind || reference&.kind.to_s,
              reference: reference,
            },
          )
        end

        def resolution_kind(reference)
          kind = reference.kind.to_s.strip.downcase
          kind = "site" if kind.empty?
          RESOLVABLE_KINDS.include?(kind) ? kind : nil
        end

        def effective_source(reference, options)
          source = reference.source.to_s.strip
          return source unless source.empty?
          return TASTE_SOURCE unless options["taste"].to_s.strip.empty?
          return FLAVOR_SOURCE unless options["flavor"].to_s.strip.empty?

          raw = local_raw_path("local", options)
          raw.to_s.strip.empty? ? "" : "local"
        end

        def load_pdf_profile(reference, path, source, diagnostics)
          content = File.binread(path)
          unless content.match?(XSLT_STYLESHEET)
            diagnostics << error(
              "invalid_profile",
              "Profile file '#{path}' is not an XSLT stylesheet",
              reference.name.to_s,
              { "path" => path, "source" => source.to_s },
            )
            return resolution(
              reference, "pdf",
              { path: path, diagnostics: dedupe(diagnostics) }
            )
          end

          profile = PdfProfile.new(
            name: reference.name.to_s,
            kind: "pdf",
            source: source.to_s,
            path: path,
            checksum: Digest::SHA256.hexdigest(content),
            media_type: PdfProfile::PDF_MEDIA_TYPE,
            size: content.bytesize,
          )
          resolution(
            reference, "pdf",
            {
              pdf_profile: profile,
              path: path,
              checksum: profile.checksum,
              diagnostics: dedupe(diagnostics),
            }
          )
        rescue SystemCallError => e
          diagnostics << error(
            "profile_not_found",
            "Cannot read profile '#{path}': #{e.message}",
            reference.name.to_s,
            { "path" => path },
          )
          resolution(
            reference, "pdf",
            { path: path, diagnostics: dedupe(diagnostics) }
          )
        end

        def load_resolved_profile(reference, kind, path, diagnostics)
          result = ProfileLoader.load_file(path, kind: kind)
          diagnostics.concat(result.diagnostics)
          if result.profile.nil? || diagnostics.any?(&:error?)
            return resolution(
              reference, kind,
              { path: path, diagnostics: dedupe(diagnostics) }
            )
          end

          build_resolution(reference, kind, result.profile, path, diagnostics)
        end

        def build_resolution(reference, kind, profile, path, diagnostics)
          if kind == "site"
            return site_resolution(reference, profile, path, diagnostics)
          end

          theme_resolution(reference, profile, path, diagnostics)
        end

        def site_resolution(reference, profile, path, diagnostics)
          reference_diagnostics(profile.file_references, profile, diagnostics)
          assets = collect_assets(profile.asset_references, profile,
                                  diagnostics)
          theme_profile = load_referenced_theme(profile, diagnostics)
          resolution(
            reference, "site",
            {
              site_profile: profile,
              theme_profile: theme_profile,
              assets: assets,
              path: path,
              checksum: profile.checksum,
              diagnostics: dedupe(diagnostics),
            }
          )
        end

        def theme_resolution(reference, profile, path, diagnostics)
          reference_diagnostics(profile.file_references, profile, diagnostics)
          assets = collect_assets(profile.asset_references, profile,
                                  diagnostics)
          resolution(
            reference, "theme",
            {
              theme_profile: profile,
              assets: assets,
              path: path,
              checksum: profile.checksum,
              diagnostics: dedupe(diagnostics),
            }
          )
        end

        def resolution(reference, kind, attributes = {})
          Resolution.new(
            {
              name: reference.name.to_s,
              kind: kind,
              reference: reference,
            }.merge(attributes),
          )
        end

        # -- source resolution -------------------------------------------

        def resolve_source_path(source, kind, options, reference, diagnostics)
          case source
          when TASTE_SOURCE
            resolve_package_path(kind, options, reference, diagnostics,
                                 package: "taste")
          when FLAVOR_SOURCE
            resolve_package_path(kind, options, reference, diagnostics,
                                 package: "flavor")
          else
            resolve_local_path(source, kind, options, reference, diagnostics)
          end
        end

        def resolve_taste_path(kind, options, reference, diagnostics)
          resolve_package_path(kind, options, reference, diagnostics,
                               package: "taste")
        end

        # A profile shipped by a package: a taste (`metanorma-taste` data
        # directory or the metanorma-<taste> gem) or a flavor (the flavor
        # gem's own data/<flavor>/ directory). The package name selects the
        # directory; `file` names the profile file inside it (the kind's
        # default when omitted).
        def resolve_package_path(kind, options, reference, diagnostics,
                                 package:)
          label = package.capitalize
          key = package
          source_name = package == "taste" ? TASTE_SOURCE : FLAVOR_SOURCE
          name = options[key].to_s.strip
          if name.empty?
            diagnostics << error(
              "invalid_profile_source",
              "Profile '#{reference.name}' from #{source_name} requires " \
              "options.#{key}",
              reference.name.to_s,
              { "source" => source_name },
            )
            return nil
          end
          unless name.match?(TASTE_NAME)
            diagnostics << error(
              "unsafe_profile_path",
              "#{label} name '#{name}' is not a safe package name",
              reference.name.to_s,
              { key => name },
            )
            return nil
          end
          file = options["file"].to_s.strip
          file = default_profile_file(kind) if file.empty?
          unless safe_relative_reference?(file)
            diagnostics << error(
              "unsafe_profile_path",
              "Profile file '#{file}' for #{label.downcase} '#{name}' is " \
              "not a safe relative path",
              reference.name.to_s,
              { key => name, "file" => file },
            )
            return nil
          end

          directory = if package == "flavor"
                        flavor_directory(name, options)
                      else
                        taste_directory(name, options)
                      end
          if directory.nil? || !File.directory?(directory)
            diagnostics << error(
              "profile_source_not_found",
              "#{label} data directory for '#{name}' was not found",
              reference.name.to_s,
              { key => name, "directory" => directory.to_s },
            )
            return nil
          end

          relative_file = file.to_s
          package_prefix = "data/#{name}/"
          if relative_file.start_with?(package_prefix)
            relative_file = relative_file.delete_prefix(package_prefix)
          end
          path = contained_file_path(relative_file, directory, reference,
                                     diagnostics,
                                     subject_prefix: "#{label.downcase} '#{name}'")
          return nil if path.nil?
          return path if File.file?(path)

          diagnostics << error(
            "profile_not_found",
            "Profile file '#{file}' was not found for #{label.downcase} " \
            "'#{name}'",
            reference.name.to_s,
            { key => name, "file" => file, "directory" => directory },
          )
          nil
        end

        def resolve_local_path(source, _kind, options, reference, diagnostics)
          raw = source
          if LOCAL_SOURCES.include?(source)
            raw = local_raw_path(source, options)
            if raw.to_s.strip.empty?
              diagnostics << error(
                "invalid_profile_source",
                "Profile '#{reference.name}' source '#{source}' requires " \
                "options.file or options.path",
                reference.name.to_s,
                { "source" => source },
              )
              return nil
            end
          end
          raw = raw.to_s.strip
          if raw.match?(EXTERNAL_SCHEME)
            diagnostics << error(
              "unsupported_profile_source",
              "Profile source '#{raw}' is a remote URL; profiles resolve " \
              "from local files or taste packages only",
              reference.name.to_s,
              { "source" => raw },
            )
            return nil
          end

          if raw.include?("\\") || raw.include?("\x00")
            diagnostics << error(
              "unsafe_profile_path",
              "Profile path '#{raw}' is not a safe path",
              reference.name.to_s,
              { "source" => raw },
            )
            return nil
          end

          resolve_local_candidates(raw, options, reference, diagnostics)
        end

        def resolve_local_candidates(raw, options, reference, diagnostics)
          roots = base_roots
          if absolute_path?(raw)
            return resolve_absolute_local(raw, roots, reference, diagnostics)
          end

          if unsafe_relative_segments?(raw)
            diagnostics << error(
              "unsafe_profile_path",
              "Profile path '#{raw}' escapes the configuration root",
              reference.name.to_s,
              { "source" => raw, "roots" => roots },
            )
            return nil
          end

          candidates = local_candidates(raw, options, roots)
          found = candidates.find { |candidate| File.file?(candidate) }
          if found.nil?
            diagnostics << error(
              "profile_not_found",
              "Profile file '#{raw}' was not found",
              reference.name.to_s,
              { "source" => raw, "searched" => candidates },
            )
            return nil
          end
          unless contained_file?(found, roots)
            diagnostics << error(
              "unsafe_profile_path",
              "Profile path '#{raw}' escapes the configuration root",
              reference.name.to_s,
              { "source" => raw, "path" => found, "roots" => roots },
            )
            return nil
          end
          found
        end

        def resolve_absolute_local(raw, roots, reference, diagnostics)
          path = File.expand_path(raw)
          unless roots.any? { |root| contained_expanded?(path, root) }
            diagnostics << error(
              "unsafe_profile_path",
              "Absolute profile path '#{raw}' is outside the allowed roots",
              reference.name.to_s,
              { "source" => raw, "roots" => roots },
            )
            return nil
          end
          unless File.file?(path)
            diagnostics << error(
              "profile_not_found",
              "Profile file '#{raw}' was not found",
              reference.name.to_s,
              { "source" => raw, "searched" => [path] },
            )
            return nil
          end
          unless contained_file?(path, roots)
            diagnostics << error(
              "unsafe_profile_path",
              "Profile path '#{raw}' escapes the configuration root",
              reference.name.to_s,
              { "source" => raw, "path" => path, "roots" => roots },
            )
            return nil
          end
          path
        end

        def local_candidates(raw, options, roots)
          names = [raw]
          file = options["file"].to_s.strip
          names << File.join(raw, file) unless file.empty?
          names.product(roots).map do |name, root|
            File.expand_path(name, root)
          end.uniq
        end

        def local_raw_path(source, options)
          return options["file"].to_s.strip if source == "file"
          return options["path"].to_s.strip if source == "path"

          [options["file"], options["path"]].map { |item| item.to_s.strip }
            .reject(&:empty?).first ||
            options["path"].to_s.strip
        end

        def base_roots
          roots = [@config_root, @root].compact.map do |item|
            File.expand_path(item.to_s)
          end.reject(&:empty?)
          roots.empty? ? [File.expand_path(Dir.pwd)] : roots.uniq
        end

        def taste_directory(taste, options)
          explicit = [options["data_dir"], options["dir"]]
            .map { |item| item.to_s.strip }.reject(&:empty?).first
          if explicit
            expanded = expand_taste_dir(explicit)
            nested = File.join(expanded, taste)
            return nested if File.directory?(nested)

            return expanded
          end
          configured = @taste_directories[taste]
          return configured unless configured.to_s.empty?

          registered_taste_directory(taste) || gem_taste_directory(taste)
        end

        # A flavor's own data package: an explicit data_dir/dir option, else
        # the flavor gem's data/<flavor>/ directory (metanorma-<flavor>).
        def flavor_directory(flavor, options)
          explicit = [options["data_dir"], options["dir"]]
            .map { |item| item.to_s.strip }.reject(&:empty?).first
          if explicit
            expanded = expand_taste_dir(explicit)
            nested = File.join(expanded, flavor)
            return nested if File.directory?(nested)

            return expanded
          end
          gem_flavor_directory(flavor)
        end

        def gem_flavor_directory(flavor)
          dir = Metanorma::Core::GemDirs.dir("metanorma-#{flavor}")
          return nil if dir.nil?

          directory = File.join(dir, "data", flavor)
          File.directory?(directory) ? directory : nil
        end

        def expand_taste_dir(path)
          return File.expand_path(path) if absolute_path?(path)

          root = base_roots.first
          File.expand_path(path, root)
        end

        def registered_taste_directory(taste)
          return nil unless defined?(Metanorma::TasteRegister)
          return nil unless Metanorma::TasteRegister.respond_to?(:get_config)

          config = Metanorma::TasteRegister.get_config(taste)
          directory = config&.directory
          directory.to_s.empty? ? nil : File.expand_path(directory)
        rescue StandardError
          nil
        end

        def gem_taste_directory(taste)
          ["metanorma-taste", "metanorma-#{taste}"].each do |gem_name|
            dir = Metanorma::Core::GemDirs.dir(gem_name) or next
            directory = File.join(dir, "data", taste)
            return directory if File.directory?(directory)
          end
          nil
        end

        def default_profile_file(kind)
          case kind
          when "theme" then "theme.yaml"
          when "pdf" then "pdf.xsl"
          else "site.yaml"
          end
        end

        # -- referenced theme profile and asset collection ---------------

        def load_referenced_theme(profile, diagnostics)
          reference = profile.theme&.profile.to_s.strip
          return nil if reference.empty?

          path = contained_file_path(
            reference, profile.source_dir, nil, diagnostics,
            subject_prefix: "profile '#{profile.id}'"
          )
          return nil if path.nil? || !File.file?(path)

          result = ProfileLoader.load_file(path, kind: "theme")
          diagnostics.concat(result.diagnostics)
          return nil if result.profile.nil? || diagnostics.any?(&:error?)

          theme = result.profile
          reference_diagnostics(theme.file_references, theme, diagnostics)
          theme
        end

        def reference_diagnostics(references, profile, diagnostics)
          references.each do |field, reference|
            next if reference.to_s.strip.empty? || external_reference?(reference)

            base = profile.source_dir
            if base.to_s.empty?
              diagnostics << error(
                "invalid_profile_reference",
                "Profile reference '#{reference}' at '#{field}' has no " \
                "profile directory",
                field,
                { "field" => field, "reference" => reference },
              )
              next
            end
            unless safe_relative_reference?(reference)
              diagnostics << error(
                "unsafe_profile_reference",
                "Profile reference '#{reference}' at '#{field}' is not a " \
                "safe relative path",
                field,
                { "field" => field, "reference" => reference },
              )
              next
            end
            path = File.expand_path(reference, base)
            unless contained_expanded?(path, base) &&
                symlink_contained?(path, base)
              diagnostics << error(
                "unsafe_profile_reference",
                "Profile reference '#{reference}' at '#{field}' escapes " \
                "the profile directory",
                field,
                {
                  "field" => field,
                  "reference" => reference,
                  "directory" => base,
                },
              )
              next
            end
            next if File.file?(path)

            # theme profiles keep their logo marks in an assets/ directory
            # beside the profile (the document HTML theme convention)
            asset = File.expand_path(File.join(base, "assets", reference))
            if contained_expanded?(asset, base) && symlink_contained?(asset, base) &&
                File.file?(asset)
              next
            end

            diagnostics << warning(
              "missing_profile_reference",
              "Profile reference '#{reference}' at '#{field}' was not found",
              field,
              {
                "field" => field,
                "reference" => reference,
                "path" => path,
              },
            )
          end
        end

        def collect_assets(references, profile, diagnostics)
          base = profile.source_dir
          return [] if base.to_s.empty?

          seen = {}
          references.each_with_object([]) do |(role, reference), assets|
            next if reference.empty? || external_reference?(reference)
            next unless safe_relative_reference?(reference)
            next if seen[reference]

            path = File.expand_path(reference, base)
            next unless contained_expanded?(path, base)
            next unless symlink_contained?(path, base)
            next unless File.file?(path)

            seen[reference] = true
            assets << build_asset(role, reference, path)
          rescue SystemCallError => e
            diagnostics << warning(
              "invalid_profile_reference",
              "Cannot read profile asset '#{reference}': #{e.message}",
              reference,
              { "reference" => reference, "error" => e.message },
            )
          end
        end

        def build_asset(role, reference, path)
          content = File.binread(path)
          media_type = MEDIA_TYPES.fetch(
            File.extname(path).downcase, "application/octet-stream"
          )
          ProfileAsset.new(
            reference: reference,
            role: role,
            source_path: path,
            media_type: media_type,
            content: content,
            checksum: Digest::SHA256.hexdigest(content),
            size: content.bytesize,
          )
        end

        # -- path safety -------------------------------------------------

        def contained_file_path(reference, base, reference_obj, diagnostics,
                                subject_prefix:)
          unless safe_relative_reference?(reference)
            diagnostics << error(
              "unsafe_profile_path",
              "Profile path '#{reference}' (#{subject_prefix}) is not a " \
              "safe relative path",
              reference_obj&.name.to_s,
              { "reference" => reference, "directory" => base },
            )
            return nil
          end
          path = File.expand_path(reference, base)
          unless contained_expanded?(path, base) &&
              symlink_contained?(path, base)
            diagnostics << error(
              "unsafe_profile_path",
              "Profile path '#{reference}' (#{subject_prefix}) escapes " \
              "its profile directory",
              reference_obj&.name.to_s,
              { "reference" => reference, "directory" => base },
            )
            return nil
          end
          path
        end

        def contained_expanded?(path, base)
          expanded = File.expand_path(path)
          prefix = File.expand_path(base)
          expanded == prefix ||
            expanded.start_with?("#{prefix}#{File::SEPARATOR}")
        end

        def contained_file?(path, roots)
          Array(roots).any? do |root|
            contained_expanded?(path, root) && symlink_contained?(path, root)
          end
        end

        def symlink_contained?(path, root)
          return true unless File.exist?(path)

          real_path = File.realpath(path)
          real_root = File.realpath(root)
          real_path == real_root ||
            real_path.start_with?("#{real_root}#{File::SEPARATOR}")
        rescue SystemCallError
          false
        end

        def safe_relative_reference?(reference)
          value = reference.to_s
          return false if value.empty?
          return false if absolute_path?(value)
          return false if value.include?("\\") || value.include?("\x00")

          segments = value.split("/")
          return false if segments.any?(&:empty?)

          !segments.intersect?([".", ".."])
        end

        def unsafe_relative_segments?(path)
          path.split("/").include?("..")
        end

        def absolute_path?(path)
          path.to_s.start_with?("/") ||
            path.to_s.match?(/\A[A-Za-z]:[\\\/]/)
        end

        def external_reference?(reference)
          text = reference.to_s.strip
          text.match?(EXTERNAL_SCHEME) || text.start_with?("data:")
        end

        def stringify_options(options)
          return {} unless options.is_a?(Hash)

          options.each_with_object({}) do |(key, value), map|
            map[key.to_s] = value
          end
        end

        def dedupe(diagnostics)
          seen = {}
          diagnostics.each_with_object([]) do |item, result|
            key = [item.code.to_s, item.subject.to_s, item.message.to_s]
            next if seen[key]

            seen[key] = true
            result << item
          end
        end

        def error(code, message, subject, details = {})
          Diagnostic.new(
            code: code,
            severity: "error",
            message: message,
            subject: subject.to_s,
            details: details,
          )
        end

        def warning(code, message, subject, details = {})
          Diagnostic.new(
            code: code,
            severity: "warning",
            message: message,
            subject: subject.to_s,
            details: details,
          )
        end
      end
    end
  end
end
