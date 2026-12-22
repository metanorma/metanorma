# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Source block of a Metanorma site manifest (`metanorma.yml`,
      # `metanorma-pdfa.yml`): the documentation source files relative to
      # the repository root.
      class MetanormaManifestSource < Lutaml::Model::Serializable
        attribute :files, :string, collection: true, default: -> { [] }

        yaml do
          map "files", to: :files
        end

        json do
          map "files", to: :files
        end
      end

      # Collection block of a Metanorma site manifest.
      class MetanormaManifestCollection < Lutaml::Model::Serializable
        attribute :name, :string
        attribute :organization, :string

        yaml do
          map "name", to: :name
          map "organization", to: :organization
        end

        json do
          map "name", to: :name
          map "organization", to: :organization
        end
      end

      # Declarative Metanorma site manifest body.
      class MetanormaSiteManifest < Lutaml::Model::Serializable
        attribute :source, MetanormaManifestSource
        attribute :collection, MetanormaManifestCollection

        yaml do
          map "source", to: :source
          map "collection", to: :collection
        end

        json do
          map "source", to: :source
          map "collection", to: :collection
        end
      end

      # Top-level document shape of a Metanorma site manifest: the body is
      # nested under the `metanorma` key.
      class MetanormaManifestDocument < Lutaml::Model::Serializable
        attribute :metanorma, MetanormaSiteManifest

        yaml do
          map "metanorma", to: :metanorma
        end

        json do
          map "metanorma", to: :metanorma
        end
      end

      # Lowers a Metanorma site manifest and its AsciiDoc sources into a
      # collection graph. Each manifest is one structural part; every listed
      # source file is a document node with provenance and a payload
      # reference to its AsciiDoc source. A source declared with
      # `options.role: spine` also yields one section node per included
      # `sections/*.adoc` file, in include order.
      #
      # Document ids are unique per manifest-relative path. Documents sharing
      # a directory whose `:language:` headers differ are modelled as
      # language variants of one identity (shared canonical identity, ids
      # suffixed with the language); every other path collision falls back to
      # its path-derived slug. A legacy `collection.yml` entry is lowered
      # through LegacyCollectionManifest into its member documents and
      # collection metadata.
      class MetanormaManifestBuilder
        HEADER_ATTRIBUTE = /\A:([A-Za-z0-9_-]+):\s*(.*)\z/
        INCLUDE_LINE = /\Ainclude::(?!\.\.)([^\[]+)\.adoc\[/
        ADOC_HEADING = /\A=+\s+(.+)\z/
        ADOC_EXTENSIONS = %w[.adoc .asciidoc .ad].freeze
        MANIFEST_EXTENSIONS = %w[.yml .yaml].freeze

        attr_reader :root, :options, :adapter_name, :manifest_path

        def initialize(root:, options:, manifest_path:,
                       adapter_name: "manifest")
          @root = File.expand_path(root.to_s)
          @options = (options || {}).transform_keys(&:to_s)
          @manifest_path = manifest_path.to_s
          @adapter_name = adapter_name
        end

        def build
          text = File.read(manifest_path)
          manifest = MetanormaManifestDocument.from_yaml(text).metanorma
          diagnostics = []
          graph = manifest.nil? ? Graph.new : graph_for(manifest, diagnostics)
          SourceResult.new(
            adapter: adapter_name,
            root: root.to_s,
            graph: graph,
            diagnostics: graph.validate.diagnostics + diagnostics,
          )
        rescue SystemCallError, Lutaml::Model::Error, Psych::Exception => e
          SourceResult.new(
            adapter: adapter_name,
            root: root.to_s,
            graph: Graph.new,
            diagnostics: [
              Diagnostic.new(
                code: "adapter_error",
                severity: "error",
                message: "Cannot load manifest '#{manifest_path}': " \
                         "#{e.message}",
                subject: manifest_path,
                details: { "adapter" => adapter_name.to_s,
                           "root" => root.to_s },
              ),
            ],
          )
        end

        private

        def graph_for(manifest, diagnostics)
          entries = []
          legacy_metadata = []
          Array(manifest.source&.files).each do |relative|
            collect_source_entries(entries, diagnostics, legacy_metadata,
                                   relative.to_s)
          end
          assign_identity_slugs(entries)

          nodes = []
          relations = []
          part = part_node(manifest.collection, legacy_metadata)
          nodes << part if part
          entries.each_with_index do |entry, index|
            node = document_node(entry, index)
            nodes << node
            if part
              relations << relation(part.id, node.id, order: index + 1,
                                                      role: role)
            end
            add_sections(nodes, relations, entry, node.id) if spine?
          end
          Graph.new(nodes: nodes, relations: relations)
        end

        def collect_source_entries(entries, diagnostics, legacy_metadata,
                                   relative)
          path = safe_relative_path(relative)
          if path.nil?
            diagnostics << diagnostic(
              "unsafe_source_path",
              "Source file '#{relative}' is not a safe relative path",
              relative,
            )
            return
          end
          full = File.expand_path(path, root)
          unless File.file?(full)
            diagnostics << diagnostic(
              "missing_source_file",
              "Source file '#{relative}' was not found under the source root",
              relative,
            )
            return
          end

          extension = File.extname(path).downcase
          if ADOC_EXTENSIONS.include?(extension)
            entries << adoc_entry(path, full)
          elsif MANIFEST_EXTENSIONS.include?(extension)
            lower_collection_manifest(entries, diagnostics, legacy_metadata,
                                      path, full)
          else
            diagnostics << warning_diagnostic(
              "unsupported_source_file",
              "Source file '#{relative}' is not an AsciiDoc document or a " \
              "legacy collection manifest; skipped",
              relative,
            )
          end
        end

        def lower_collection_manifest(entries, diagnostics, legacy_metadata,
                                      relative, full)
          result = LegacyCollectionManifest.new(
            root: root, manifest_path: full,
          ).lower
          diagnostics.concat(Array(result[:diagnostics]))
          metadata = result[:metadata]
          legacy_metadata << metadata if metadata && !metadata.empty?
          Array(result[:documents]).each do |document|
            path = document[:relative].to_s
            next if entries.any? { |entry| entry[:relative] == path }

            entry = adoc_entry(path, File.expand_path(path, root))
            entry[:identifier] = document[:identifier]
            entry[:legacy_manifest] = metadata && metadata["legacy_manifest"]
            entries << entry
          end
        end

        def adoc_entry(relative, full_path)
          header = parse_adoc_header(full_path)
          {
            relative: relative,
            full_path: full_path,
            header: header,
            language: header[:attrs]["language"].to_s.strip,
            identifier: nil,
            legacy_manifest: nil,
          }
        end

        # -- identity and slugs -------------------------------------------

        def assign_identity_slugs(entries)
          return if entries.empty?

          prefix = common_directory_prefix(entries)
          entries.each do |entry|
            stripped = stripped_relative(entry[:relative], prefix)
            entry[:base_slug] = document_slug(entry[:relative])
            entry[:path_slug] = Graph.slug(
              stripped.sub(/\.[^.\/]+\z/, ""),
            )
            dir = File.dirname(stripped)
            entry[:dir_slug] = dir == "." ? "" : Graph.slug(dir)
          end

          entries.group_by { |entry| entry[:base_slug] }.each do |slug, group|
            if group.length == 1
              assign_slug(group.first, slug, slug)
            else
              group.group_by { |entry| File.dirname(entry[:relative]) }
                .each_value do |dir_group|
                  assign_collision_group(dir_group)
                end
            end
          end
          disambiguate_slugs(entries)
        end

        def assign_collision_group(group)
          languages = group.map { |entry| entry[:language].to_s.strip }
          if group.length > 1 && languages.none?(&:empty?) &&
              languages.uniq.length == languages.length
            canonical = group.first[:dir_slug]
            canonical = group.first[:path_slug] if canonical.empty?
            group.each do |entry|
              assign_slug(
                entry,
                "#{canonical}-#{Graph.slug(entry[:language])}",
                canonical,
              )
              entry[:variant_group] = true
            end
          else
            group.each do |entry|
              slug = if group.length == 1 && !entry[:dir_slug].to_s.empty?
                       entry[:dir_slug]
                     else
                       entry[:path_slug]
                     end
              assign_slug(entry, slug, slug)
            end
          end
        end

        def assign_slug(entry, slug, canonical_slug)
          entry[:slug] = slug
          entry[:canonical_slug] = canonical_slug
        end

        def disambiguate_slugs(entries)
          entries.group_by { |entry| entry[:slug] }.each_value do |group|
            next if group.length < 2

            group.each do |entry|
              next if entry[:variant_group]

              assign_slug(entry, entry[:path_slug], entry[:path_slug])
            end
          end
          entries.group_by { |entry| entry[:slug] }.each_value do |group|
            next if group.length < 2

            group.each_with_index do |entry, index|
              assign_slug(entry, "#{entry[:path_slug]}-#{index + 1}",
                          entry[:path_slug])
            end
          end
          disambiguate_canonicals(entries)
        end

        def disambiguate_canonicals(entries)
          entries.group_by { |entry| entry[:canonical_slug] }
            .each_value do |group|
              next if group.length < 2

              directory_count = group.map do |entry|
                File.dirname(entry[:relative])
              end.uniq.length
              next if directory_count == 1 &&
                group.all? { |entry| entry[:variant_group] }

              group.each do |entry|
                entry[:canonical_slug] = entry[:path_slug]
              end
            end
        end

        def common_directory_prefix(entries)
          return [] if entries.length < 2

          directories = entries.map do |entry|
            parent = File.dirname(File.dirname(entry[:relative]))
            parent.split("/").reject { |segment| segment == "." }
          end
          prefix = directories.first
          directories.each do |parts|
            common = []
            prefix.each_with_index do |segment, index|
              break unless parts[index] == segment

              common << segment
            end
            prefix = common
            break if prefix.empty?
          end
          prefix
        end

        def stripped_relative(relative, prefix)
          segments = relative.split("/")
          if !prefix.empty? && segments[0, prefix.length] == prefix
            stripped = segments[prefix.length..].join("/")
            return stripped unless stripped.empty?
          end
          relative
        end

        # -- nodes --------------------------------------------------------

        def part_node(collection, legacy_metadata)
          title = collection&.name.to_s.strip
          if title.empty?
            title = Array(legacy_metadata).filter_map do |metadata|
              metadata["title"].to_s.strip
            end.find { |value| !value.empty? }.to_s
          end
          return nil if title.empty?

          slug = Graph.slug(title)
          metadata = compact("organization" => collection&.organization,
                             "role" => role)
          Array(legacy_metadata).each { |item| metadata.merge!(item) }
          InformationNode.new(
            id: "part-#{slug}",
            kind: "part",
            title: title,
            identity: Identity.new(canonical: "urn:metanorma:part:#{slug}"),
            variant: base_variant,
            metadata: metadata,
          )
        end

        def document_node(entry, index)
          header = entry[:header]
          attrs = header[:attrs]
          slug = entry[:slug]
          InformationNode.new(
            id: "document-#{slug}",
            kind: "document",
            title: document_title(header, attrs, slug),
            identity: Identity.new(
              canonical: "urn:metanorma:document:#{entry[:canonical_slug]}",
              aliases: document_aliases,
            ),
            variant: document_variant(attrs),
            source_bindings: [source_binding(entry[:relative])],
            payload: PayloadReference.new(
              family: "metanorma-document",
              ref: entry[:relative],
              media_type: "application/vnd.metanorma+adoc",
            ),
            metadata: document_metadata(entry, index),
          )
        end

        def add_sections(nodes, relations, entry, document_node_id)
          document_path = entry[:full_path]
          document_relative = entry[:relative]
          base_dir = File.dirname(document_path)
          order = 0
          File.readlines(document_path).each do |line|
            match = line.match(INCLUDE_LINE)
            next if match.nil?

            relative_section = match[1].to_s
            next unless relative_section.start_with?("sections/")

            section_path = File.expand_path("#{relative_section}.adoc",
                                            base_dir)
            next unless File.file?(section_path)

            order += 1
            node = section_node(section_path, relative_section, order,
                                document_relative)
            nodes << node
            relations << relation(
              document_node_id,
              node.id,
              order: order,
              role: "section",
            )
          end
        end

        def section_node(section_path, relative_section, order,
                         document_relative)
          title = first_heading(section_path)
          kind = section_kind(title)
          slug = Graph.slug(relative_section)
          anchor = source_anchor(section_path)
          section_relative = File.join(File.dirname(document_relative),
                                       "#{relative_section}.adoc")
          payload = if anchor.nil?
                      nil
                    else
                      PayloadReference.new(
                        family: "metanorma-document",
                        ref: "#{document_relative}##{anchor}",
                        media_type: "application/vnd.metanorma+adoc",
                      )
                    end
          InformationNode.new(
            id: "#{kind}-#{slug}",
            kind: kind,
            title: title,
            identity: Identity.new(
              canonical: "urn:metanorma:#{kind}:#{slug}",
            ),
            variant: base_variant,
            source_bindings: [
              source_binding(section_relative, locator: slug),
            ],
            payload: payload,
            metadata: compact(
              "anchor" => anchor || slug,
              "order" => order,
              "source_section" => relative_section,
              "source_document" => document_relative,
              "role" => "spine",
            ),
          )
        end

        # The explicit `[[anchor]]` of a section source file; the compiled
        # section keeps this id, so the section routes to a model fragment.
        def source_anchor(path)
          File.readlines(path).first(10).each do |line|
            match = line.strip.match(/\A\[\[([^\[\]]+)\]\]\z/)
            return match[1] unless match.nil?
          end
          nil
        end

        def section_kind(title)
          title.match?(/\A(Appendix|Annex)\b/i) ? "annex" : "section"
        end

        # -- parsing helpers ---------------------------------------------

        def parse_adoc_header(path)
          title = nil
          attrs = {}
          File.readlines(path).each do |line|
            text = line.chomp
            if title.nil? && text.start_with?("= ")
              title = text.sub(/\A=\s+/, "").strip
            elsif (match = text.match(HEADER_ATTRIBUTE))
              attrs[match[1]] = match[2].strip
            end
          end
          { title: title, attrs: attrs }
        end

        def first_heading(path)
          File.readlines(path).each do |line|
            match = line.chomp.match(ADOC_HEADING)
            return match[1].strip if match
          end
          File.basename(path, ".*")
        end

        def document_slug(relative)
          dir = File.dirname(relative)
          base = if dir.to_s == "."
                   File.basename(relative, ".*")
                 else
                   File.basename(dir)
                 end
          Graph.slug(base)
        end

        def document_title(header, attrs, slug)
          intro = attrs["title-intro-en"].to_s.strip
          main = attrs["title-main-en"].to_s.strip
          return "#{intro}: #{main}" unless intro.empty? || main.empty?
          return main unless main.empty?
          return intro unless intro.empty?

          header[:title].to_s.empty? ? slug : header[:title].to_s
        end

        def document_metadata(entry, index)
          attrs = entry[:header][:attrs]
          metadata = compact(
            "docnumber" => attrs["docnumber"],
            "doctype" => attrs["doctype"],
            "edition" => attrs["edition"],
            "revdate" => attrs["revdate"],
            "status" => attrs["status"],
            "docidentifier" => attrs["docidentifierx"] ||
              attrs["docidentifier"],
            "title_intro_en" => attrs["title-intro-en"],
            "title_main_en" => attrs["title-main-en"],
            "language" => entry[:language],
            "source_file" => entry[:relative],
            "order" => index + 1,
            "role" => role,
          )
          metadata["identifier"] = entry[:identifier] if entry[:identifier]
          if entry[:legacy_manifest]
            metadata["legacy_manifest"] = entry[:legacy_manifest]
          end
          metadata
        end

        def base_variant
          Variant.new(locale: "en", language: "en", script: "Latn",
                      direction: "ltr")
        end

        # Source-declared citation aliases (for example the ISO designation of
        # a spine document) become node identity aliases, so cross-document
        # citations can resolve to the document.
        def document_aliases
          Array(options["aliases"]).map(&:to_s)
            .reject { |value| value.strip.empty? }
        end

        def document_variant(attrs)
          language = attrs["language"].to_s.strip
          language = "en" if language.empty?
          locale = attrs["locale"].to_s.strip
          locale = language if locale.empty?
          script = attrs["script"].to_s.strip
          script = "Latn" if script.empty?
          direction = attrs["direction"].to_s.strip
          direction = "ltr" if direction.empty?
          Variant.new(
            edition: if attrs["edition"].to_s.strip.empty?
                       nil
                     else
                       attrs["edition"].to_s.strip
                     end,
            locale: locale,
            language: language,
            script: script,
            stage: if attrs["status"].to_s.strip.empty?
                     nil
                   else
                     attrs["status"].to_s.strip
                   end,
            direction: direction,
          )
        end

        def source_binding(relative, locator: nil)
          SourceBinding.new(
            adapter: adapter_name,
            root: root.to_s,
            path: relative,
            locator: locator,
          )
        end

        def relation(from, to, order: nil, role: nil)
          Relation.new(
            type: "contains",
            from: from.to_s,
            to: to.to_s,
            order: order,
            role: role,
          )
        end

        def role
          value = options["role"].to_s.strip
          value.empty? ? "member" : value
        end

        def spine?
          role == "spine"
        end

        def safe_relative_path(value)
          text = value.to_s.strip
          return nil if text.empty?
          return nil if text.start_with?("/") || text.include?("\\")
          return nil if text.include?("\x00")

          segments = text.split("/")
          return nil if segments.any? do |segment|
            segment.empty? ||
              segment == "." || segment == ".."
          end

          text
        end

        def compact(hash)
          hash.transform_keys(&:to_s).reject do |_key, value|
            value.nil? || (value.respond_to?(:empty?) && value.empty?)
          end
        end

        def diagnostic(code, message, subject)
          Diagnostic.new(
            code: code,
            severity: "error",
            message: message,
            subject: subject.to_s,
            details: { "adapter" => adapter_name.to_s, "root" => root.to_s },
          )
        end

        def warning_diagnostic(code, message, subject)
          Diagnostic.new(
            code: code,
            severity: "warning",
            message: message,
            subject: subject.to_s,
            details: { "adapter" => adapter_name.to_s, "root" => root.to_s },
          )
        end
      end
    end
  end
end
