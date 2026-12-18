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
      class MetanormaManifestBuilder
        HEADER_ATTRIBUTE = /\A:([A-Za-z0-9_-]+):\s*(.*)\z/
        INCLUDE_LINE = /\Ainclude::(?!\.\.)([^\[]+)\.adoc\[/
        ADOC_HEADING = /\A=+\s+(.+)\z/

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
          nodes = []
          relations = []
          part = part_node(manifest.collection)
          nodes << part if part
          Array(manifest.source&.files).each_with_index do |relative, index|
            add_document(nodes, relations, diagnostics, part,
                         relative.to_s, index)
          end
          Graph.new(nodes: nodes, relations: relations)
        end

        def add_document(nodes, relations, diagnostics, part, relative, index)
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

          node = document_node(full, path, index)
          nodes << node
          if part
            relations << relation(part.id, node.id, order: index + 1,
                                                    role: role)
          end
          add_sections(nodes, relations, full, path) if spine?
        end

        # -- nodes --------------------------------------------------------

        def part_node(collection)
          title = collection&.name.to_s.strip
          return nil if title.empty?

          slug = Graph.slug(title)
          InformationNode.new(
            id: "part-#{slug}",
            kind: "part",
            title: title,
            identity: Identity.new(canonical: "urn:metanorma:part:#{slug}"),
            variant: base_variant,
            metadata: compact("organization" => collection&.organization,
                              "role" => role),
          )
        end

        def document_node(full_path, relative, index)
          header = parse_adoc_header(full_path)
          attrs = header[:attrs]
          slug = document_slug(relative)
          InformationNode.new(
            id: "document-#{slug}",
            kind: "document",
            title: document_title(header, attrs, slug),
            identity: Identity.new(
              canonical: "urn:metanorma:document:#{slug}",
              aliases: document_aliases,
            ),
            variant: document_variant(attrs),
            source_bindings: [source_binding(relative)],
            payload: PayloadReference.new(
              family: "metanorma-document",
              ref: relative,
              media_type: "application/vnd.metanorma+adoc",
            ),
            metadata: document_metadata(attrs, relative, index),
          )
        end

        def add_sections(nodes, relations, document_path, document_relative)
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
              document_id(document_relative),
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

        def document_id(relative)
          "document-#{document_slug(relative)}"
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

        def document_metadata(attrs, relative, index)
          compact(
            "docnumber" => attrs["docnumber"],
            "doctype" => attrs["doctype"],
            "edition" => attrs["edition"],
            "revdate" => attrs["revdate"],
            "status" => attrs["status"],
            "docidentifier" => attrs["docidentifierx"] ||
              attrs["docidentifier"],
            "title_intro_en" => attrs["title-intro-en"],
            "title_main_en" => attrs["title-main-en"],
            "source_file" => relative,
            "order" => index + 1,
            "role" => role,
          )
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
          Variant.new(
            edition: if attrs["edition"].to_s.strip.empty?
                       nil
                     else
                       attrs["edition"].to_s.strip
                     end,
            locale: "en",
            language: if attrs["language"].to_s.strip.empty?
                        "en"
                      else
                        attrs["language"].to_s.strip
                      end,
            script: "Latn",
            stage: if attrs["status"].to_s.strip.empty?
                     nil
                   else
                     attrs["status"].to_s.strip
                   end,
            direction: "ltr",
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
      end
    end
  end
end
