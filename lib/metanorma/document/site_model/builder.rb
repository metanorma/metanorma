# frozen_string_literal: true

require "base64"

module Metanorma
  module Document
    class SiteModel < Lutaml::Model::Serializable
      # Builds a SiteModel from a collection graph, a selected view and an
      # output layout. Path policy, collisions, orphaned entries, unresolved
      # links and redirect problems become typed diagnostics on the model.
      class Builder
        REFERENCE_LINK_TYPES = Collection::Relation::REFERENCE_TYPES
        LANGUAGE_FIELDS = %i[locale language].freeze
        DEFAULT_VARIANT_VALUES = %w[latest current].freeze
        FALLBACK_SKIP_KEYS = %w[collections collection description summary
                                abstract].freeze

        def initialize(graph:, view:, layout:, site: nil, profile: nil,
                       **options)
          @graph = graph
          @scope = options[:graph_scope] ||
            Collection::GraphScope.new(
              graph,
              collection: options[:collection],
              edition: options[:edition],
            )
          @view = view
          @layout = layout
          @site = site
          @profile = profile
          @option_metadata = options[:metadata] || {}
          @option_assets = options[:assets] || []
          @option_theme = options[:theme]
          @option_profiles = options[:profiles] || []
          @site_profile = options[:site_profile]
          @theme_profile = options[:theme_profile]
          @option_profile_assets = options[:profile_assets] || []
          @payloads = options[:payloads] || {}
          @payload_documents = options[:payload_documents] ||
            options[:documents] || {}
          @payload_roots = options[:payload_roots] || {}
          @content_renderer_class = options[:content_renderer_class]
          @content_theme = options[:content_theme]
          @content_fallback = options[:content_fallback] == true
          @skip_aggregate_content = options[:skip_aggregate_content] == true
          @slice_payloads = normalize_slice_payloads(options[:slice_payloads])
          @link_routes = normalize_link_routes(options[:link_routes])
          @validate_start_route = options[:validate_start_route] != false
          @locale_variants_input =
            normalize_locale_variants(options[:locale_variants])
          @entry_derived = normalize_entry_derived(options[:entry_derived])
        end

        # Computes the route path for every entry of a view/layout pair
        # without building a full SiteModel. The pipeline uses this to resolve
        # links to nodes routed by sibling outputs in the same site.
        def self.route_index(graph:, view:, layout:, site: nil, profile: nil,
                             **)
          new(
            graph: graph, view: view, layout: layout, site: site,
            profile: profile, **
          ).route_index
        end

        def route_index
          reset
          policy = routing_policy
          style = effective_style(policy)
          base_path = normalize_base_path(@site&.base_path)
          entries = @view.entries(@scope)
          layout_result = @layout.envelopes(entries)
          layout_result.envelopes.each_with_object({}) do |envelope, routes|
            route_rel, = route_paths(envelope.path.to_s, style)
            route_path = join_route(
              base_path, route_rel, trailing_slash: policy.trailing_slash
            )
            envelope.entries.each do |entry|
              id = entry.node&.id.to_s
              next if id.empty?

              routes[id] ||= route_path
            end
          end
        end

        def build
          reset
          policy = routing_policy
          validate_policy(policy)
          style = effective_style(policy)
          base_path = normalize_base_path(@site&.base_path)

          entries = @view.entries(@scope)
          layout_result = @layout.envelopes(entries)
          append_diagnostics(layout_result.diagnostics)
          append_view_diagnostics
          append_graph_diagnostics

          build_routes(layout_result, policy, base_path, style)
          build_view_entries
          meta = build_metadata(base_path, policy, entries)
          assign_route_urls(meta)
          apply_locale_variants(meta)
          attach_contents(meta)
          attach_headings
          redirects = build_redirects(base_path, policy)
          apply_route_aliases(redirects)
          report_orphans(entries)

          theme_ref, profile_refs = build_profiles
          profile_assets = build_profile_assets
          theme_tokens = build_theme_tokens(profile_assets)

          model = SiteModel.new(
            schema_version: SCHEMA_VERSION,
            contract_version: CONTRACT_VERSION,
            view_name: @view.name,
            layout_name: @layout.name,
            metadata: meta,
            routes: @routes,
            view_entries: @view_entries,
            navigation: build_navigation(meta),
            variants: build_variants,
            locale_variants: @locale_variants_model,
            redirects: redirects,
            search: build_search,
            assets: normalize_assets(profile_asset_refs(profile_assets)),
            theme: theme_ref,
            theme_tokens: theme_tokens,
            site_profile: @site_profile,
            theme_profile: @theme_profile,
            profile_assets: profile_assets,
            profiles: profile_refs,
            sitemap: build_sitemap(meta),
            robots: build_robots(meta, base_path),
            not_found: build_not_found(base_path, policy),
            structured_data: build_structured_data(meta),
            diagnostics: @diagnostics,
          )
          model.embedded_files = @embedded_files
          model
        end

        private

        def reset
          @diagnostics = []
          @diagnostic_keys = {}
          @routes = []
          @envelopes = []
          @view_entries = []
          @route_by_node_id = {}
          @entry_by_node_id = {}
          @collection_entry_by_node_id = {}
          @placed_node_ids = {}
          @placed_collection_entries = []
          @used_chunk_paths = {}
          @content_assets = []
          @content_asset_keys = {}
          @embedded_files = {}
          @omitted_route_paths = {}
        end

        # -- diagnostics -------------------------------------------------

        def add_diagnostic(code, message, subject, details = {},
                           severity: "error")
          diagnostic = Collection::Diagnostic.new(
            code: code,
            severity: severity,
            message: message,
            subject: subject.to_s,
            details: details,
          )
          append_diagnostic(diagnostic)
        end

        def append_diagnostics(diagnostics)
          Array(diagnostics).each { |diagnostic| append_diagnostic(diagnostic) }
        end

        def append_diagnostic(diagnostic)
          key = [diagnostic.code, diagnostic.subject, diagnostic.message]
          return if @diagnostic_keys[key]

          @diagnostic_keys[key] = true
          @diagnostics << diagnostic
        end

        # -- input validation --------------------------------------------

        def routing_policy
          @site&.routing_policy || profile_routing_policy ||
            Collection::RoutingPolicy.new
        end

        def profile_routing_policy
          defaults = @site_profile&.route_defaults
          return nil if defaults.nil?

          style = profile_html_extension_style(defaults.html_extension)
          trailing = defaults.trailing_slash
          return nil if style.nil? && trailing.nil?

          Collection::RoutingPolicy.new(
            html_extension_style: style || "default",
            trailing_slash: trailing.nil? ? false : trailing,
          )
        end

        def profile_html_extension_style(value)
          text = value.to_s.strip
          return nil if text.empty?

          text == "html" ? "default" : text
        end

        def validate_policy(policy)
          style = policy.html_extension_style.to_s
          return if Collection::RoutingPolicy::HTML_EXTENSION_STYLES
            .include?(style)

          add_diagnostic(
            "invalid_routing_policy",
            "Unknown html_extension_style '#{style}'",
            "site",
            {
              "html_extension_style" => style,
              "allowed" => Collection::RoutingPolicy::HTML_EXTENSION_STYLES,
            },
          )
        end

        def effective_style(policy)
          style = policy.html_extension_style.to_s
          return style if Collection::RoutingPolicy::HTML_EXTENSION_STYLES
            .include?(style)

          "default"
        end

        def append_view_diagnostics
          append_diagnostics(@view.validate_structure.diagnostics)
          return if @view.query.nil?

          append_diagnostics(@view.query.validate(@scope).diagnostics)
        end

        def append_graph_diagnostics
          append_diagnostics(@graph.validate.diagnostics)
        end

        # -- routes ------------------------------------------------------

        def build_routes(layout_result, policy, base_path, style)
          used_routes = {}
          used_files = {}
          layout_result.envelopes.each do |envelope|
            raw = envelope.path.to_s
            route_rel, file_rel = route_paths(raw, style)
            route_path = join_route(base_path, route_rel,
                                    trailing_slash: policy.trailing_slash)
            entry_ids = envelope.entries.filter_map do |entry|
              entry.node&.id&.to_s
            end
            next if colliding_route?(used_routes, used_files,
                                     route_path, file_rel, entry_ids)

            primary = envelope.entries.first
            node = primary&.node
            route = Route.new(
              path: route_path,
              file_path: file_rel,
              layout_path: raw,
              key: envelope.key,
              title: primary&.title,
              kind: node&.kind,
              entry_ids: entry_ids,
              primary_entry_id: entry_ids.first,
              variant: variant_string(node),
              locale: node&.variant_scope&.locale,
              edition: node&.variant_scope&.edition,
              canonical: true,
              aliases: [],
              data_chunk: data_chunk_path(route_path),
            )
            used_routes[route_path] = true
            used_files[file_rel] = route_path
            @routes << route
            @envelopes << [route, envelope]
          end
        end

        def colliding_route?(used_routes, used_files, route_path,
                             file_rel, entry_ids)
          if used_routes.key?(route_path)
            add_diagnostic(
              "route_collision",
              "Route path collision at '#{route_path}'",
              route_path,
              { "path" => route_path, "entry_ids" => entry_ids },
            )
            return true
          end
          if used_files.key?(file_rel)
            add_diagnostic(
              "file_collision",
              "File path collision at '#{file_rel}'",
              file_rel,
              {
                "path" => file_rel,
                "route_paths" => [used_files[file_rel], route_path],
              },
            )
            return true
          end
          false
        end

        def route_paths(raw, style)
          path = raw.to_s.sub(%r{\A/+}, "")
          case style
          when "drop"
            rel = path.sub(/\.html?\z/, "")
            [rel, rel]
          when "indexify"
            indexify_paths(path)
          else
            [path, path]
          end
        end

        def indexify_paths(path)
          if path == "index.html" || path.end_with?("/index.html")
            dir = path == "index.html" ? "" : path.delete_suffix("index.html")
            [dir, path]
          else
            base = path.sub(/\.html?\z/, "").sub(%r{/+\z}, "")
            return ["", "index.html"] if base.empty?

            ["#{base}/", "#{base}/index.html"]
          end
        end

        def join_route(base_path, relative, trailing_slash: false)
          base = base_path.to_s.sub(%r{\A/+}, "").sub(%r{/+\z}, "")
          rel = relative.to_s.sub(%r{\A/+}, "")
          path = if rel.empty?
                   base.empty? ? "/" : "/#{base}/"
                 else
                   parts = []
                   parts << base unless base.empty?
                   parts << rel
                   "/#{parts.join('/')}"
                 end
          if trailing_slash && !path.end_with?("/") &&
              !path.match?(/\.[A-Za-z0-9]+\z/)
            path = "#{path}/"
          end
          path
        end

        def normalize_base_path(value)
          path = value.to_s.strip
          return "" if path.empty? || path == "/"

          path = path.sub(%r{/+\z}, "")
          path = "/#{path}" unless path.start_with?("/")
          path
        end

        def data_chunk_path(route_path)
          slug = Collection::Graph.slug(route_path.to_s)
          slug = "route" if slug.empty?
          candidate = "data/#{slug}.json"
          index = 2
          while @used_chunk_paths[candidate]
            candidate = "data/#{slug}-#{index}.json"
            index += 1
          end
          @used_chunk_paths[candidate] = true
          candidate
        end

        def variant_string(node)
          return nil if node.nil?

          scope = node.variant_scope.to_scope_hash
          return nil if scope.empty?

          scope.map { |key, value| "#{key}=#{value}" }.join(",")
        end

        # -- view entries -------------------------------------------------

        def build_view_entries
          @envelopes.each do |route, envelope|
            envelope.entries.each do |collection_entry|
              add_collection_entry(collection_entry, route)
            end
          end
          resolve_entry_context
        end

        def add_collection_entry(collection_entry, route)
          node = collection_entry.node
          id = node&.id.to_s
          if @route_by_node_id.key?(id)
            add_diagnostic(
              "duplicate_route_entry",
              "Entry '#{id}' is assigned to multiple routes",
              id,
              {
                "entry_id" => id,
                "routes" => [@route_by_node_id[id], route.path],
              },
            )
            return
          end
          @route_by_node_id[id] = route.path
          @placed_node_ids[id] = true
          @placed_collection_entries << collection_entry
          @collection_entry_by_node_id[id] = collection_entry
          entry = build_view_entry(collection_entry, route)
          @view_entries << entry
          @entry_by_node_id[id] = entry
        end

        def build_view_entry(collection_entry, route)
          node = collection_entry.node
          scope = node&.variant_scope
          ViewEntry.new(
            id: node&.id.to_s,
            route: route.path,
            title: collection_entry.title || node&.title,
            node_type: node&.kind,
            variant: variant_string(node),
            locale: scope&.locale,
            edition: scope&.edition,
            address: collection_entry.address,
            anchor: collection_entry.anchor,
            numbering: collection_entry.numbering,
            level: collection_entry.level,
            parent_id: collection_entry.ancestors.last&.id,
            ancestors: collection_entry.ancestors.map(&:id),
            description: entry_description(node),
            canonical_identity: node&.canonical_id,
            payload: node&.payload,
            payload_key: view_entry_payload_key(collection_entry),
          )
        end

        # The payload member an entry resolves from: its node's own payload
        # reference, or the nearest ancestor node's (a clause/section
        # fragment resolves from its part/document payload).
        def view_entry_payload_key(collection_entry)
          keys = [payload_ref_key(collection_entry.node&.payload&.ref)]
          Array(collection_entry.ancestors).reverse_each do |ancestor|
            node = @scope.node_by_id(ancestor.id) ||
              @scope.resolve(ancestor.id)
            keys << payload_ref_key(node&.payload&.ref)
          end
          keys.compact.find { |key| !key.empty? }
        end

        def payload_ref_key(value)
          text = value.to_s
          text = text.split("#", 2).first if text.include?("#")
          text.empty? ? nil : text
        end

        # A slice restricts which payload members are resolved for content;
        # routes, entries, navigation, search and sitemap stay full. nil
        # means a full (non-sliced) build; an empty collection is a slice
        # that owns no payload keys.
        def normalize_slice_payloads(value)
          return nil if value.nil?

          keys = if value.is_a?(Hash)
                   value.keys
                 elsif value.respond_to?(:to_a)
                   value.to_a
                 else
                   [value]
                 end
          keys.each_with_object({}) do |key, set|
            text = payload_ref_key(key)
            set[text] = true if text
          end
        end

        def slice_payloads_mode?
          !@slice_payloads.nil?
        end

        def slice_entry?(entry)
          return true unless slice_payloads_mode?

          key = entry.payload_key
          key = payload_ref_key(entry.payload&.ref) if key.to_s.empty?
          !key.nil? && @slice_payloads.key?(key)
        end

        def entry_description(node)
          return nil if node.nil?

          %w[description summary abstract].each do |key|
            value = node.metadata_value(key)
            return value.to_s unless value.nil? || value.to_s.empty?
          end
          nil
        end

        def resolve_entry_context
          @view_entries.each do |entry|
            collection_entry = @collection_entry_by_node_id[entry.id]
            next if collection_entry.nil?

            entry.breadcrumb = build_breadcrumb(entry, collection_entry)
            entry.links = build_links(entry, collection_entry)
          end
        end

        def build_breadcrumb(entry, collection_entry)
          crumbs = collection_entry.ancestors.map do |ancestor|
            Breadcrumb.new(
              id: ancestor.id,
              kind: ancestor.kind,
              title: ancestor.title,
              route: @route_by_node_id[ancestor.id],
            )
          end
          crumbs << Breadcrumb.new(
            id: entry.id, kind: entry.node_type, title: entry.title,
            route: entry.route
          )
          crumbs
        end

        def build_links(entry, collection_entry)
          collection_entry.outgoing_links.map do |outgoing|
            target_node = resolve_link_target(outgoing.target)
            target_id = target_node&.id || outgoing.target
            target_route = @route_by_node_id[target_id] ||
              @route_by_node_id[outgoing.target.to_s] ||
              link_route_for(target_id) ||
              link_route_for(outgoing.target)
            report_unresolved_link(entry, collection_entry, outgoing,
                                   target_node, target_route)
            Link.new(
              type: outgoing.type,
              target: target_id,
              title: outgoing.target_title || target_node&.title ||
                outgoing.target,
              route: target_route,
            )
          end
        end

        def resolve_link_target(reference)
          target = @scope.resolve(reference)
          return target if target

          candidates = @scope.resolve_all(reference)
          candidates.find { |node| @route_by_node_id.key?(node.id.to_s) } ||
            candidates.first
        end

        def report_unresolved_link(entry, collection_entry, outgoing,
                                   target_node, target_route)
          return if target_route
          return unless REFERENCE_LINK_TYPES.include?(outgoing.type.to_s)
          return if target_node.nil?

          add_diagnostic(
            "unresolved_internal_link",
            "Link from '#{entry.id}' to '#{outgoing.target}' has no route " \
            "in this site model",
            outgoing.target.to_s,
            {
              "from" => collection_entry.node&.id.to_s,
              "target" => outgoing.target.to_s,
              "type" => outgoing.type.to_s,
            },
          )
        end

        # -- payload content rendering -----------------------------------

        def attach_headings
          @view_entries.reject(&:omitted).group_by(&:route).each_value do |entries|
            HeadingExtractor.new(entries).apply
          end
        end

        def attach_contents(meta)
          has_payload = @view_entries.any? do |entry|
            entry.payload && entry.payload.ref.to_s != ""
          end
          if @payloads.empty? && @payload_documents.empty? && !has_payload &&
              !slice_payloads_mode?
            return
          end

          catalog = PayloadCatalog.new(
            payloads: catalog_payloads,
            documents: catalog_documents,
          )
          resolutions = resolve_payloads(catalog)
          index = ContentIndex.new(@view_entries, resolutions,
                                   aliases: entry_aliases)
          resolutions.each do |entry_id, resolution|
            entry = @entry_by_node_id[entry_id]
            render_entry_content(entry, resolution, meta, index)
          end
          omit_unresolved_fragment_entries(resolutions)
        end

        def catalog_payloads
          return @payloads unless slice_payloads_mode?

          @payloads.select do |key, _|
            @slice_payloads.key?(payload_ref_key(key))
          end
        end

        def catalog_documents
          return @payload_documents unless slice_payloads_mode?

          @payload_documents.select do |key, _|
            @slice_payloads.key?(payload_ref_key(key))
          end
        end

        # A clause/section view entry with no payload of its own is rendered
        # from a fragment of its ancestor payload's model tree. A node with
        # no counterpart there (for example a heading swallowed by the
        # source parser so absent from the presentation model) would render
        # an empty page: mark it omitted and drop its route, with a warning.
        def omit_unresolved_fragment_entries(resolutions)
          aggregates = @skip_aggregate_content ? aggregate_entry_ids : {}
          omitted = @view_entries.select do |entry|
            next false if entry.content || resolutions.key?(entry.id)
            next false if slice_payloads_mode? && !slice_entry?(entry)

            fragment_entry?(entry) && !aggregates[entry.id.to_s]
          end
          return if omitted.empty?

          record_omitted_fragments(omitted)
        end

        def fragment_entry?(entry)
          PayloadCatalog::FRAGMENT_KINDS.include?(entry.node_type.to_s)
        end

        def record_omitted_fragments(omitted)
          ids = {}
          routes = {}
          omitted.each do |entry|
            ids[entry.id.to_s] = true
            routes[entry.route.to_s] = true
            entry.omitted = true
            add_diagnostic(
              "omitted_unresolved_fragment",
              "View entry '#{entry.id}' has no counterpart in any payload " \
              "model tree; its page is omitted",
              entry.id,
              {
                "entry_id" => entry.id,
                "node_id" => entry.id,
                "kind" => entry.node_type.to_s,
                "title" => entry.title.to_s,
                "route" => entry.route.to_s,
                "reason" => "no_payload_fragment",
              },
              severity: "warning",
            )
          end
          @routes.each do |route|
            next unless route.entry_ids.any? { |id| ids[id.to_s] }

            @omitted_route_paths[route.path.to_s] = true
          end
          omitted.each do |entry|
            path = entry.route.to_s
            @omitted_route_paths[path] = true unless path.empty?
          end
          @routes.reject! do |route|
            route.entry_ids.any? { |id| ids[id.to_s] }
          end
          ids.each_key { |id| @route_by_node_id.delete(id) }
          clean_omitted_references(ids, routes)
        end

        def clean_omitted_references(ids, routes)
          @view_entries.each do |entry|
            next if entry.omitted

            Array(entry.breadcrumb).each do |crumb|
              crumb.route = nil if ids[crumb.id.to_s]
            end
            Array(entry.links).each do |link|
              link.route = nil if routes[link.route.to_s]
            end
          end
        end

        def entry_aliases
          @view_entries.each_with_object({}) do |entry, map|
            collection_entry = @collection_entry_by_node_id[entry.id]
            node = collection_entry&.node
            next if node.nil?

            aliases = node.aliases.to_a.map(&:to_s).reject(&:empty?)
            map[entry.id] = aliases unless aliases.empty?
          end
        end

        def resolve_payloads(catalog)
          resolutions = {}
          aggregates = aggregate_entry_ids
          @view_entries.each do |entry|
            next if @skip_aggregate_content && aggregates[entry.id.to_s]
            next if slice_payloads_mode? && !slice_entry?(entry)

            collection_entry = @collection_entry_by_node_id[entry.id]
            node = collection_entry&.node
            resolution = catalog.resolve(
              node, ancestors: entry_ancestor_nodes(collection_entry),
            )
            if resolution
              resolutions[entry.id] = resolution
            elsif node&.payload&.ref.to_s != ""
              if @content_fallback
                resolutions[entry.id] = fallback_resolution(node)
              else
                report_unresolved_payload(entry, node)
              end
            end
          end
          resolutions
        end

        # The ancestor graph nodes of a view entry's collection entry, root
        # first. A clause/section view entry carries no payload of its own:
        # its page content is the fragment of the node inside the payload
        # model tree of its nearest ancestor that carries a payload.
        def entry_ancestor_nodes(collection_entry)
          return [] if collection_entry.nil?

          Array(collection_entry.ancestors).filter_map do |ancestor|
            @scope.node_by_id(ancestor.id) || @scope.resolve(ancestor.id)
          end
        end

        # Entry ids that are ancestors of other entries in this view. When
        # skip_aggregate_content is enabled, these aggregate pages act as
        # navigation hubs and do not embed the full child content again.
        def aggregate_entry_ids
          @view_entries.each_with_object({}) do |entry, set|
            Array(entry.ancestors).each { |ancestor| set[ancestor.to_s] = true }
          end
        end

        def normalize_link_routes(link_routes)
          return {} unless link_routes.is_a?(Hash)

          link_routes.each_with_object({}) do |(key, route), map|
            id = key.to_s
            value = route.to_s
            next if id.empty? || value.empty?

            map[id] ||= value
          end
        end

        def link_route_for(reference)
          id = reference.to_s
          id.empty? ? nil : @link_routes[id]
        end

        def fallback_resolution(node)
          ref = node.payload&.ref.to_s
          PayloadCatalog::Resolution.new(
            content: fallback_content(node),
            source_ref: ref,
            family: node.payload&.family.to_s,
          )
        end

        def fallback_content(node)
          Content.new(
            media_type: "text/html",
            html: fallback_content_html(node),
            text: fallback_content_text(node),
            source_ref: node.payload&.ref.to_s,
          )
        end

        def fallback_content_text(node)
          description = metadata_description(node)
          return node.title.to_s if description.nil? || description.empty?

          "#{node.title}: #{description}"
        end

        def fallback_content_html(node)
          escape = RenderHelpers.method(:escape)
          lines = []
          kind = node.kind.to_s
          lines << %(<section class="entry-summary" data-entry-kind="#{escape.call(kind)}">)
          title = node.title.to_s
          lines << "<h1>#{escape.call(title)}</h1>" unless title.empty?
          description = metadata_description(node)
          if description
            lines << "<p>#{escape.call(description)}</p>"
          end
          rows = fallback_metadata_rows(node)
          unless rows.empty?
            lines << '<dl class="entry-metadata">'
            rows.each do |key, value|
              lines << "  <dt>#{escape.call(key)}</dt>"
              lines << "  <dd>#{escape.call(value)}</dd>"
            end
            lines << "</dl>"
          end
          lines << "</section>"
          lines.join("\n")
        end

        def metadata_description(node)
          %w[description summary abstract].each do |key|
            value = node.metadata_value(key)
            next if value.nil? || value.to_s.empty?

            return value.to_s
          end
          nil
        end

        def fallback_metadata_rows(node)
          metadata = node.metadata
          return [] unless metadata.is_a?(Hash)

          metadata.keys.map(&:to_s).uniq.sort.filter_map do |key|
            next if FALLBACK_SKIP_KEYS.include?(key)

            value = metadata.key?(key) ? metadata[key] : metadata[key.to_sym]
            text = metadata_display_value(value)
            next if text.empty?

            [key, text]
          end
        end

        def metadata_display_value(value)
          case value
          when nil then ""
          when Hash
            value.keys.map(&:to_s).sort.filter_map do |key|
              entry = value.key?(key) ? value[key] : value[key.to_sym]
              text = metadata_display_value(entry)
              next if text.empty?

              "#{key}: #{text}"
            end.join("; ")
          when Array
            value.filter_map do |item|
              text = metadata_display_value(item)
              text.empty? ? nil : text
            end.join(", ")
          else
            value.to_s
          end
        end

        def report_unresolved_payload(entry, node)
          ref = node.payload.ref.to_s
          add_diagnostic(
            "unresolved_payload",
            "View entry '#{entry.id}' payload '#{ref}' has no model " \
            "or content in this site build",
            ref,
            {
              "entry_id" => entry.id,
              "ref" => ref,
              "family" => node.payload.family.to_s,
            },
          )
        end

        def render_entry_content(entry, resolution, meta, index)
          if resolution.content
            entry.content = resolution.content
            return
          end

          document = resolution.document || resolution.model
          resolver = ContentLinkResolver.new(
            index.targets, current_route: entry.route,
                           scoped_targets: index.document_targets(document),
                           file_resolver: lambda do |target|
                             resolve_payload_file(resolution, entry, meta, target)
                           end,
                           locality_resolver: lambda do |target, locality|
                             index.citation_locality_href(
                               target, locality, document: document,
                             )
                           end
          )
          originals = rewrite_payload_assets(resolution, entry, meta)
          renderer = ContentRenderer.new(
            link_resolver: resolver,
            renderer_class: @content_renderer_class,
            theme: @content_theme,
            citation_localities: citation_localities_for(document),
          )
          content = renderer.render(
            resolution.model,
            document: resolution.document,
            source_ref: resolution.source_ref,
          )
          entry.content = externalize_data_uri_images(
            content, resolution, meta
          )
          report_missing_content_links(entry, resolver)
        rescue StandardError => e
          add_diagnostic(
            "payload_render_error",
            "Cannot render payload for entry '#{entry.id}': " \
            "#{e.class}: #{e.message}",
            entry.id,
            {
              "entry_id" => entry.id,
              "source_ref" => resolution.source_ref.to_s,
              "error_class" => e.class.name,
              "message" => e.message,
            },
          )
        ensure
          restore_payload_assets(originals) if originals
        end

        DATA_URI_IMAGE = /src="data:(image\/[a-zA-Z0-9.+-]+);base64,([^"]+)"/
        EMBEDDED_IMAGE_EXTENSIONS = {
          "image/png" => "png",
          "image/jpeg" => "jpg",
          "image/jpg" => "jpg",
          "image/gif" => "gif",
          "image/svg+xml" => "svg",
          "image/webp" => "webp",
          "image/tiff" => "tiff",
          "image/bmp" => "bmp",
        }.freeze
        private_constant :DATA_URI_IMAGE, :EMBEDDED_IMAGE_EXTENSIONS

        def externalize_data_uri_images(content, resolution, meta)
          html = content.html.to_s
          return content unless html.match?(DATA_URI_IMAGE)

          updated = html.gsub(DATA_URI_IMAGE) do
            media_type = Regexp.last_match(1)
            encoded = Regexp.last_match(2).to_s
            bytes = begin
              Base64.decode64(encoded)
            rescue StandardError
              nil
            end
            if bytes.nil? || bytes.empty?
              Regexp.last_match(0)
            else
              site_path = embedded_image_path(media_type, bytes, resolution)
              register_embedded_asset(site_path, media_type, bytes)
              %(src="#{meta.href_for(site_path)}")
            end
          end
          Content.new(
            media_type: content.media_type,
            html: updated,
            text: content.text,
            source_ref: content.source_ref,
          )
        end

        def embedded_image_path(media_type, bytes, resolution)
          doc_key = Collection::Graph.slug(resolution.doc_key.to_s)
          doc_key = "document" if doc_key.empty?
          extension = EMBEDDED_IMAGE_EXTENSIONS[media_type.to_s.downcase] ||
            "bin"
          digest = RenderHelpers.checksum(bytes)[0, 16]
          "assets/content/#{doc_key}/images/embedded-#{digest}.#{extension}"
        end

        def register_embedded_asset(site_path, media_type, bytes)
          @embedded_files ||= {}
          @embedded_files[site_path] ||= bytes
          register_asset_bytes(site_path, media_type, bytes)
        end

        def register_asset_bytes(site_path, media_type, bytes)
          return if @content_asset_keys[site_path]

          @content_asset_keys[site_path] = true
          @content_assets << SiteBundle::AssetRef.new(
            path: site_path,
            kind: RenderHelpers.asset_kind(site_path, media_type),
            media_type: media_type,
            checksum: RenderHelpers.checksum(bytes),
            size: bytes.bytesize,
          )
        end

        # A model-absolute asset (outside any payload root): the bytes are
        # carried on the model's embedded files so both serializers emit
        # them with the site.
        def register_external_asset(node, site_path, full)
          return if @content_asset_keys[site_path]

          content = File.binread(full)
          media_type = node.nil? ? "" : ModelWalker.attribute(node, :type).to_s
          if media_type.empty?
            media_type = RenderHelpers.media_type_for(site_path)
          end
          @embedded_files ||= {}
          @embedded_files[site_path] ||= content
          register_asset_bytes(site_path, media_type, content)
        end

        def citation_localities_for(document)
          return nil if document.nil?

          @citation_localities_cache ||= {}.compare_by_identity
          @citation_localities_cache[document] ||=
            build_citation_localities(document)
        end

        def build_citation_localities(document)
          maps = {}
          ModelWalker.each_node(document) do |node|
            next unless node.is_a?(Lutaml::Model::Serializable)

            attrs = node.class.attributes
            next unless attrs.key?(:locality_stack) || attrs.key?(:locality)

            id = attrs.key?(:id) ? node.id.to_s : ""
            next if id.empty?

            texts = citation_locality_texts(node, attrs)
            maps[id] = texts.join(" ") unless texts.empty?
          end
          maps
        end

        def citation_locality_texts(node, attrs)
          stacks = if attrs.key?(:locality_stack)
                     Array(node.locality_stack)
                   else
                     []
                   end
          localities = stacks.flat_map do |stack|
            stack.respond_to?(:locality) ? Array(stack.locality) : []
          end
          localities.concat(Array(node.locality)) if attrs.key?(:locality)
          localities.filter_map do |locality|
            next nil unless locality.respond_to?(:reference_from)

            text = locality.reference_from.to_s.strip
            next nil if text.empty?

            locality_reference(locality, text)
          end
        end

        def locality_reference(locality, text)
          if locality.is_a?(Lutaml::Model::Serializable) &&
              locality.class.attributes.key?(:type)
            type = locality.type.to_s.strip
            return "#{type}:#{text}" unless type.empty?
          end
          text
        end

        def report_missing_content_links(entry, resolver)
          resolver.missing.each_key do |target|
            add_diagnostic(
              "unresolved_internal_link",
              "Link from '#{entry.id}' to '#{target}' has no route " \
              "in this site model",
              target,
              {
                "from" => entry.id,
                "target" => target,
                "type" => "xref",
              },
            )
          end
        end

        def rewrite_payload_assets(resolution, entry, meta)
          root = payload_root_for(resolution)

          originals = []
          ModelWalker.each_node(resolution.model) do |node|
            next unless image_node?(node)

            source = ModelWalker.attribute(node, :source).to_s
            next if skip_asset_source?(source, node)
            next if root.nil? && !source.start_with?("/")

            rewritten = rewrite_payload_asset(
              node, source, root, resolution, entry, meta
            )
            originals << [node, source, rewritten] if rewritten
          end
          originals
        end

        def restore_payload_assets(originals)
          originals.each do |node, source, rewritten|
            next if rewritten.nil?

            node.source = source
          end
        end

        def payload_root_for(resolution)
          key = resolution.doc_key.to_s
          return nil if key.empty?

          root = @payload_roots[key] || @payload_roots[key.to_sym]
          root.to_s.empty? ? nil : root.to_s
        end

        def image_node?(node)
          return false unless node.is_a?(Lutaml::Model::Serializable)

          attributes = node.class.attributes
          attributes.key?(:source) && attributes.key?(:alt) &&
            attributes.key?(:inline_svg)
        end

        def skip_asset_source?(source, node)
          return true if source.empty?
          return true if source.start_with?("data:", "http://", "https://",
                                            "//")
          # A leading slash is a model-absolute file reference when it names
          # a file on disk (a document header imagesdir rebased to an
          # absolute path); otherwise it is a site-absolute URL.
          return true if source.start_with?("/") && !File.file?(source)

          inline = ModelWalker.attribute(node, :inline_svg).to_s
          !inline.empty?
        end

        def rewrite_payload_asset(node, source, root, resolution, entry, meta)
          return rewrite_absolute_payload_asset(
            node, source, resolution, entry, meta
          ) if source.start_with?("/")

          normalized = source.delete_prefix("./")
          unless FileWriter.safe?(normalized)
            report_invalid_payload_asset(source, resolution, entry)
            return nil
          end

          full = File.expand_path(normalized, root)
          root_prefix = File.expand_path(root)
          unless full.start_with?("#{root_prefix}#{File::SEPARATOR}")
            report_invalid_payload_asset(source, resolution, entry)
            return nil
          end

          unless File.file?(full)
            report_missing_payload_asset(source, resolution, entry)
            return nil
          end

          site_path = payload_asset_path(resolution, normalized)
          register_content_asset(node, site_path, full)
          node.source = meta.href_for(site_path)
          true
        end

        # A model-absolute asset reference (a document imagesdir rebased to
        # its absolute path): its bytes are read from the referenced file and
        # emitted under a content-addressed site path so neither serializer
        # needs a payload root for it.
        def rewrite_absolute_payload_asset(node, source, resolution, entry,
                                           meta)
          full = File.expand_path(source)
          unless File.file?(full)
            report_missing_payload_asset(source, resolution, entry)
            return nil
          end

          digest = RenderHelpers.checksum(source)[0, 12]
          site_path = payload_asset_path(
            resolution, "external/#{digest}/#{File.basename(full)}",
          )
          register_external_asset(node, site_path, full)
          node.source = meta.href_for(site_path)
          true
        end

        def report_invalid_payload_asset(source, resolution, entry)
          add_diagnostic(
            "invalid_payload_asset",
            "Payload asset '#{source}' for entry '#{entry.id}' is not a " \
            "safe relative path",
            source,
            {
              "entry_id" => entry.id,
              "source" => source,
              "document" => resolution.doc_key.to_s,
            },
          )
        end

        def report_missing_payload_asset(source, resolution, entry)
          add_diagnostic(
            "missing_payload_asset",
            "Payload asset '#{source}' for entry '#{entry.id}' was not found",
            source,
            {
              "entry_id" => entry.id,
              "source" => source,
              "document" => resolution.doc_key.to_s,
              "root" => payload_root_for(resolution).to_s,
            },
          )
        end

        def payload_asset_path(resolution, normalized)
          doc_key = Collection::Graph.slug(resolution.doc_key.to_s)
          doc_key = "document" if doc_key.empty?
          "assets/content/#{doc_key}/#{normalized}"
        end

        def register_content_asset(node, site_path, full)
          return if @content_asset_keys[site_path]

          media_type = node.nil? ? "" : ModelWalker.attribute(node, :type).to_s
          if media_type.empty?
            media_type = RenderHelpers.media_type_for(site_path)
          end
          register_asset_bytes(site_path, media_type, File.binread(full))
        end

        # Resolves a relative file link in rendered document content to an
        # emitted content asset beside the document's payload root (images,
        # attachments, generated diagrams).
        def resolve_payload_file(resolution, entry, meta, target)
          root = payload_root_for(resolution)
          return nil if root.nil?

          text = target.to_s
          return nil if text.empty? || text.start_with?("#")
          return nil if text.start_with?("/", "//") ||
            text.match?(/\A[a-z][a-z0-9+.-]*:/i)

          file_path, fragment = text.split("#", 2)
          return nil if file_path.to_s.empty?

          normalized = file_path.delete_prefix("./")
          unless FileWriter.safe?(normalized)
            add_diagnostic(
              "invalid_payload_asset",
              "Payload link '#{text}' for entry '#{entry.id}' is not a " \
              "safe relative path",
              text,
              { "entry_id" => entry.id, "target" => text },
            )
            return nil
          end

          root_expanded = File.expand_path(root)
          full = File.expand_path(normalized, root_expanded)
          unless full.start_with?("#{root_expanded}#{File::SEPARATOR}")
            add_diagnostic(
              "invalid_payload_asset",
              "Payload link '#{text}' for entry '#{entry.id}' escapes " \
              "the payload root",
              text,
              { "entry_id" => entry.id, "target" => text },
            )
            return nil
          end

          unless File.file?(full)
            add_diagnostic(
              "missing_payload_asset",
              "Payload link '#{text}' for entry '#{entry.id}' was not found",
              normalized,
              {
                "entry_id" => entry.id,
                "target" => text,
                "document" => resolution.doc_key.to_s,
                "root" => root.to_s,
              },
            )
            return nil
          end

          site_path = payload_asset_path(resolution, normalized)
          register_content_asset(nil, site_path, full)
          href = meta.href_for(site_path)
          href = "#{href}##{fragment}" if fragment && !fragment.empty?
          ContentLinkResolver::MemberLink.new(href)
        end

        # -- metadata ------------------------------------------------------

        def build_metadata(base_path, policy, entries)
          title = metadata_title
          site_meta = @site&.metadata || {}
          Metadata.new(
            title: title,
            description: metadata_description_for(site_meta),
            site_name: metadata_site_name(site_meta, title),
            language: metadata_language(site_meta, entries),
            direction: metadata_direction(site_meta),
            base_url: option_metadata(:base_url) || @site&.base_url,
            base_path: base_path.empty? ? nil : base_path,
            start_route: resolve_start_route(base_path, policy),
            keywords: metadata_keywords(site_meta),
            edit_url: @site&.edit_url,
          )
        end

        def metadata_title
          title = option_metadata(:title) ||
            metadata_value(site_meta_hash, :title) ||
            @site_profile&.title || @view.name.to_s
          title.to_s.empty? ? "Site" : title
        end

        def site_meta_hash
          @site&.metadata || {}
        end

        def metadata_description_for(site_meta)
          option_metadata(:description) ||
            metadata_value(site_meta, :description) ||
            @site_profile&.description
        end

        def metadata_site_name(site_meta, title)
          option_metadata(:site_name) ||
            metadata_value(site_meta, :site_name) ||
            profile_metadata_value(:site_name) || title
        end

        def metadata_language(site_meta, entries)
          option_metadata(:language) ||
            metadata_value(site_meta, :language) ||
            @site_profile&.language ||
            profile_metadata_value(:locale) ||
            default_language(entries)
        end

        def metadata_direction(site_meta)
          option_metadata(:direction) ||
            metadata_value(site_meta, :direction) ||
            @site_profile&.direction || "ltr"
        end

        def metadata_keywords(site_meta)
          Array(
            option_metadata(:keywords) ||
            metadata_value(site_meta, :keywords) ||
            profile_metadata_value(:keywords),
          ).map(&:to_s)
        end

        def option_metadata(key)
          @option_metadata[key.to_sym] || @option_metadata[key.to_s]
        end

        def metadata_value(hash, key)
          return nil unless hash.respond_to?(:[])

          hash[key.to_s] || hash[key.to_sym]
        end

        def profile_metadata_value(key)
          metadata = @site_profile&.metadata
          return nil if metadata.nil? || !metadata.respond_to?(key)

          metadata.public_send(key)
        end

        def default_language(entries)
          entries.each do |entry|
            scope = entry.node&.variant_scope
            LANGUAGE_FIELDS.each do |field|
              value = scope&.public_send(field).to_s
              return value unless value.empty?
            end
          end
          "en"
        end

        def resolve_start_route(base_path, policy)
          configured = @site&.start_route.to_s.strip
          profile_default = @site_profile&.route_defaults&.start_route
            .to_s.strip
          raw = configured.empty? ? profile_default : configured
          root = join_route(base_path, "")
          return default_start_route(base_path, root) if raw.empty?

          candidates = start_route_candidates(raw, base_path, policy)
          found = candidates.find do |candidate|
            @routes.any? { |route| route.path == candidate }
          end
          return found if found
          return default_start_route(base_path, root) if root_index_start?(raw)
          return default_start_route(base_path, root) unless @validate_start_route

          start_route_diagnostic(raw, configured, candidates)
          default_start_route(base_path, root)
        end

        def root_index_start?(raw)
          raw.to_s.sub(%r{\A/+}, "") == "index.html"
        end

        def start_route_diagnostic(raw, configured, candidates)
          if configured.empty?
            add_diagnostic(
              "unresolved_profile_start_route",
              "Profile start route '#{raw}' is not among the site routes; " \
              "using the derived start route",
              raw,
              { "start_route" => raw, "candidates" => candidates },
              severity: "warning",
            )
          else
            add_diagnostic(
              "unresolved_start_route",
              "Start route '#{raw}' is not among the site routes",
              raw,
              { "start_route" => raw, "candidates" => candidates },
            )
          end
        end

        def default_start_route(base_path, root)
          index = @routes.find { |route| route.layout_path == "index.html" }
          return index.path if index

          rooted = [root, join_route(base_path, "", trailing_slash: true)]
          route = @routes.find { |item| rooted.include?(item.path) }
          return route.path if route

          @routes.first&.path || root
        end

        def start_route_candidates(raw, base_path, policy)
          style = effective_style(policy)
          if raw.start_with?("/")
            candidates = [raw]
            unless base_path.empty? || route_within_base_path?(raw, base_path)
              candidates << join_route(base_path, raw.sub(%r{\A/+}, ""),
                                       trailing_slash: policy.trailing_slash)
            end
            if policy.trailing_slash && !raw.end_with?("/")
              candidates << "#{raw.sub(%r{/+\z}, '')}/"
            end
            candidates
          else
            rel, = route_paths(raw, style)
            [
              join_route(base_path, rel,
                         trailing_slash: policy.trailing_slash),
              join_route(base_path, raw,
                         trailing_slash: policy.trailing_slash),
            ]
          end.uniq
        end

        def route_within_base_path?(raw, base_path)
          normalized = base_path.to_s.sub(%r{/+\z}, "")
          return false if normalized.empty?
          return true if raw == normalized

          raw.start_with?("#{normalized}/")
        end

        def absolute_url(base_url, path, base_path: nil)
          RenderHelpers.absolute_url(base_url, path,
                                     base_path: base_path)
        end

        # -- route URLs, alternates, aliases -----------------------------

        def assign_route_urls(meta)
          @routes.each do |route|
            route.canonical_url = absolute_url(meta.base_url, route.path,
                                               base_path: meta.base_path)
          end
          alternate_groups.each_value do |group|
            assign_alternates(group)
          end
        end

        def alternate_groups
          groups = Hash.new { |hash, key| hash[key] = [] }
          @routes.each do |route|
            entry = @entry_by_node_id[route.primary_entry_id]
            canonical = entry&.canonical_identity.to_s
            next if canonical.empty?

            groups[canonical] << route
          end
          groups
        end

        def assign_alternates(group)
          return if group.length < 2

          alternates = group.filter_map do |route|
            entry = @entry_by_node_id[route.primary_entry_id]
            language = entry&.locale.to_s
            next if language.empty?

            Alternate.new(
              hreflang: language,
              path: route.path,
              href: route.canonical_url || route.path,
            )
          end.uniq(&:hreflang).sort_by(&:hreflang)
          return if alternates.length < 2

          group.each { |route| route.alternates = alternates }
        end

        # -- locale variants (M4) ------------------------------------------

        # Applies the locale-variant derive output to the model: the
        # model-level locale_variants view (parity, capabilities, routing)
        # and each entry's derived variant_route / hreflang / alternates /
        # html_dir / writing_mode. Entry-derived data is keyed by node id or
        # address; routes without entry-derived data are matched against the
        # view's routing routes by shared identity and locale. The derived
        # alternates (including x-default) replace the heuristic alternates,
        # and their paths resolve to this model's routes when the same
        # identity and locale is routed here.
        def apply_locale_variants(meta)
          view = normalize_locale_variants(@locale_variants_input)
          return if view.nil? && @entry_derived.empty?

          @locale_route_lookup = locale_route_lookup
          view = resolve_locale_variant_view(view)
          @locale_variants_view = view
          @routes.each do |route|
            entry = @entry_by_node_id[route.primary_entry_id.to_s]
            variant_route, derived = locale_variant_for(route, entry, view)
            variant_route = resolve_locale_variant_route(variant_route)
            apply_locale_variant(route, entry, variant_route, derived, meta)
          end
          @locale_variants_model = view || synthesized_locale_variants
        end

        def normalize_locale_variants(value)
          case value
          when nil then nil
          when SiteBundle::LocaleVariants then value
          when Hash
            return nil if value.empty?

            SiteBundle::LocaleVariants.from_hash(stringify_keys(value))
          else
            raise ArgumentError,
                  "locale_variants must be a SiteBundle::LocaleVariants or " \
                  "a Hash, got #{value.class}"
          end
        end

        def normalize_entry_derived(value)
          return {} unless value.is_a?(Hash)

          value.each_with_object({}) do |(key, item), map|
            next unless item.is_a?(Hash)

            map[key.to_s] = stringify_keys(item)
          end
        end

        def stringify_keys(value)
          case value
          when Hash
            value.each_with_object({}) do |(key, item), map|
              map[key.to_s] = stringify_keys(item)
            end
          when Array
            value.map { |item| stringify_keys(item) }
          else
            value
          end
        end

        def locale_route_lookup
          lookup = Hash.new { |hash, key| hash[key] = [] }
          @routes.each do |route|
            entry = @entry_by_node_id[route.primary_entry_id.to_s]
            locale = route_locale(route, entry)
            next if locale.empty?

            identity_candidates(entry, route).each do |identity|
              candidates = lookup[[identity, locale]]
              candidates << route unless candidates.include?(route)
            end
          end
          lookup
        end

        # Resolves a locale variant path against this model's routes: the
        # route for the same identity and locale (and edition when given)
        # wins; otherwise the path is normalized to the site base path.
        def resolved_locale_route_path(identity, locale, edition, fallback)
          lookup = @locale_route_lookup ||
            (@locale_route_lookup = locale_route_lookup)
          key = [identity.to_s, locale.to_s]
          candidates = lookup.key?(key) ? lookup[key] : []
          route = if !edition.to_s.empty?
                    candidates.find do |item|
                      item.edition.to_s == edition.to_s
                    end || candidates.first
                  else
                    candidates.first
                  end
          return route.path if route

          raw = fallback.to_s.strip
          return fallback if raw.empty?

          normalized = normalize_locale_variant_path(raw)
          found = @routes.find { |item| item.path.to_s == normalized }
          found ? found.path : normalized
        end

        # The model-level locale_variants view resolved onto this model's
        # routes: route, alternate and selector paths point at the emitted
        # site routes when the identity/locale is routed here.
        def resolve_locale_variant_view(view)
          return nil if view.nil?

          normalized = SiteBundle::LocaleVariants.from_hash(view.to_hash)
          routing = normalized.routing
          return normalized if routing.nil?

          routing.routes.each do |item|
            item.path = resolved_locale_route_path(item.identity, item.locale,
                                                   item.edition, item.path)
            item.alternates.each do |alternate|
              alternate.path = resolved_locale_route_path(
                item.identity, alternate.locale, item.edition,
                alternate.path
              )
            end
          end
          routing.selectors.each do |selector|
            target = routing.routes.find do |item|
              item.identity.to_s == selector.identity.to_s &&
                item.locale.to_s == selector.locale.to_s &&
                (selector.edition.to_s.empty? ||
                  item.edition.to_s == selector.edition.to_s)
            end
            selector.path = normalize_locale_variant_path(selector.path)
            selector.target_path = if target
                                     target.path
                                   else
                                     normalize_locale_variant_path(
                                       selector.target_path
                                     )
                                   end
          end
          normalized
        end

        def resolve_locale_variant_route(variant_route)
          return nil if variant_route.nil?

          copy = SiteBundle::LocaleRoute.from_hash(variant_route.to_hash)
          copy.path = resolved_locale_route_path(copy.identity, copy.locale,
                                                 copy.edition, copy.path)
          copy.alternates.each do |alternate|
            alternate.path = resolved_locale_route_path(
              copy.identity, alternate.locale, copy.edition, alternate.path
            )
          end
          copy
        end

        def identity_candidates(entry, route)
          values = []
          values << entry.canonical_identity if entry
          values << entry.address if entry
          values << entry.id if entry
          values << route.primary_entry_id if route
          values.map(&:to_s).reject(&:empty?).uniq
        end

        def route_locale(route, entry)
          route.locale.to_s.strip.empty? ? entry&.locale.to_s : route.locale.to_s
        end

        def locale_variant_for(route, entry, view)
          derived = entry_derived_for(route, entry)
          variant_route = locale_route_from(derived)
          if variant_route.nil? && view&.routing
            variant_route = matched_locale_route(view, route, entry)
          end
          return [nil, nil] if variant_route.nil? && derived.nil?

          [variant_route, derived || {}]
        end

        def entry_derived_for(route, entry)
          keys = []
          keys << entry.id if entry
          keys << entry.address if entry
          keys << entry.canonical_identity if entry
          keys << route.primary_entry_id
          keys.concat(Array(route.entry_ids))
          keys.map(&:to_s).reject(&:empty?).uniq.each do |key|
            derived = @entry_derived[key]
            return derived if derived
          end
          nil
        end

        def locale_route_from(derived)
          raw = derived && derived["variant_route"]
          case raw
          when SiteBundle::LocaleRoute then raw
          when Hash then SiteBundle::LocaleRoute.from_hash(raw)
          end
        rescue Lutaml::Model::Error, ArgumentError
          nil
        end

        def matched_locale_route(view, route, entry)
          routes = Array(view.routing&.routes)
          return nil if routes.empty?

          identities = identity_candidates(entry, route)
          locale = route_locale(route, entry)
          candidates = routes.select do |item|
            identities.include?(item.identity.to_s)
          end
          return nil if candidates.empty?

          unless locale.empty?
            narrowed = candidates.select { |item| item.locale.to_s == locale }
            candidates = narrowed unless narrowed.empty?
          end
          edition = (route.edition || entry&.edition).to_s
          unless edition.empty?
            narrowed = candidates.select do |item|
              item.edition.to_s == edition
            end
            candidates = narrowed unless narrowed.empty?
          end
          candidates.first
        end

        def apply_locale_variant(route, entry, variant_route, derived, meta)
          capability = locale_capability_for(variant_route, route, entry)
          direction_dir, direction_mode = direction_descriptor(variant_route)
          hreflang = first_present(derived["hreflang"],
                                   variant_route&.hreflang)
          html_dir = first_present(derived["html_dir"],
                                   capability&.html_dir, direction_dir)
          writing_mode = first_present(derived["writing_mode"],
                                       capability&.writing_mode,
                                       direction_mode)
          language = first_present(variant_route&.language)
          alternates = locale_alternates_for(derived, variant_route, route,
                                             entry, meta)
          route.variant_route = variant_route if variant_route
          route.hreflang = hreflang if hreflang
          route.language = language if language
          route.html_dir = html_dir if html_dir
          route.writing_mode = writing_mode if writing_mode
          unless variant_route.nil? || variant_route.canonical.nil?
            route.canonical = variant_route.canonical
          end
          route.alternates = alternates unless alternates.empty?
          return if entry.nil?

          entry.variant_route = variant_route if variant_route
          entry.hreflang = hreflang if hreflang
          entry.html_dir = html_dir if html_dir
          entry.writing_mode = writing_mode if writing_mode
          entry.alternates = alternates unless alternates.empty?
        end

        def first_present(*values)
          values.map { |value| value.to_s.strip }
                .find { |value| !value.empty? }
        end

        RTL_SCRIPTS = %w[Adlm Arab Hebr Mand Mendo Nkoo Rohg Syrc Thaa Yezi].freeze

        def direction_descriptor(variant_route)
          return nil if variant_route.nil?

          direction = variant_route.direction.to_s.strip.downcase
          if direction.empty? && rtl_script?(variant_route.script)
            direction = "rtl"
          end
          case direction
          when "rtl" then ["rtl", "horizontal-tb"]
          when "ttb" then ["ltr", "vertical-rl"]
          when "btt" then ["ltr", "vertical-lr"]
          when "ltr", "" then ["ltr", "horizontal-tb"]
          end
        end

        def rtl_script?(script)
          RTL_SCRIPTS.any? { |item| item.casecmp?(script.to_s) }
        end

        def locale_capability_for(variant_route, route, entry)
          checks = Array(@locale_variants_view&.capabilities&.checks)
          return nil if checks.empty?

          identities = []
          identities << variant_route.identity if variant_route
          identities.concat(identity_candidates(entry, route))
          identities = identities.map(&:to_s).reject(&:empty?).uniq
          locale = first_present(variant_route&.locale,
                                 route_locale(route, entry))
          checks.find do |check|
            identities.include?(check.identity.to_s) &&
              (locale.nil? || check.locale.to_s == locale)
          end
        end

        def locale_alternates_for(derived, variant_route, route, entry, meta)
          raw = derived["alternates"]
          raw = variant_route.alternates if raw.nil? && variant_route
          list = Array(raw).filter_map do |item|
            case item
            when SiteBundle::Alternate then item
            when Hash then SiteBundle::Alternate.from_hash(item)
            end
          end
          return [] if list.empty?

          identities = []
          identities << variant_route.identity if variant_route
          identities.concat(identity_candidates(entry, route))
          identities = identities.map(&:to_s).reject(&:empty?).uniq
          list.filter_map do |alternate|
            hreflang = alternate.hreflang.to_s.strip
            next if hreflang.empty?

            locale = alternate_locale(alternate, hreflang)
            path = resolve_locale_alternate_path(alternate, identities, locale)
            next if path.to_s.empty?

            Alternate.new(
              hreflang: hreflang,
              path: path,
              href: absolute_url(meta.base_url, path,
                                 base_path: meta.base_path),
              locale: locale,
            )
          end
        end

        def alternate_locale(alternate, hreflang)
          locale = alternate.locale.to_s.strip
          return locale unless locale.empty?

          hreflang.to_s.split("-").first.to_s
        end

        def resolve_locale_alternate_path(alternate, identities, locale)
          identities.each do |identity|
            path = resolved_locale_route_path(identity, locale, nil,
                                              alternate.path)
            return path unless path.to_s.empty?
          end
          raw = alternate.path.to_s.strip
          return "" if raw.empty?

          normalize_locale_variant_path(raw)
        end

        def normalize_locale_variant_path(value)
          raw = value.to_s.strip
          return "" if raw.empty?

          base_path = normalize_base_path(@site&.base_path)
          if raw.start_with?("/")
            return raw if base_path.empty? || raw == base_path ||
              raw.start_with?("#{base_path}/")

            return "#{base_path}#{raw}"
          end
          base_path.empty? ? "/#{raw}" : "#{base_path}/#{raw}"
        end

        def synthesized_locale_variants
          routes = @routes.filter_map(&:variant_route)
          return nil if routes.empty?

          SiteBundle::LocaleVariants.new(
            routing: SiteBundle::LocaleRouting.new(
              routes: routes.sort_by do |item|
                [item.identity.to_s, item.locale.to_s, item.script.to_s,
                 item.direction.to_s, item.edition.to_s,
                 item.prerelease ? "1" : "0"]
              end,
              selectors: [],
              valid: true,
            ),
          )
        end

        def build_redirects(base_path, policy)
          configured = @site&.redirects || []
          redirect_map = {}
          result = configured.each_with_index.filter_map do |redirect, index|
            build_redirect(redirect, index, base_path, policy, redirect_map)
          end
          result, redirect_map = drop_redirects_to_omitted(result, redirect_map)
          validate_redirect_targets(result, redirect_map)
          detect_redirect_loops(redirect_map)
          result
        end

        # A redirect whose target route was omitted (the node had no
        # counterpart in the payload model tree) cannot be emitted; drop it
        # and any redirects chaining to it rather than failing validation.
        def drop_redirects_to_omitted(result, redirect_map)
          return [result, redirect_map] if @omitted_route_paths.empty?

          dropped = {}
          loop do
            changed = false
            result.each do |redirect|
              next if dropped[redirect.from]
              next unless @omitted_route_paths.key?(redirect.to.to_s) ||
                          dropped[redirect.to]

              dropped[redirect.from] = true
              changed = true
            end
            break unless changed
          end
          return [result, redirect_map] if dropped.empty?

          kept = result.reject { |redirect| dropped[redirect.from] }
          remaining_map = redirect_map.reject do |from, to|
            dropped[from] || dropped[to]
          end
          [kept, remaining_map]
        end

        def build_redirect(redirect, index, base_path, policy, redirect_map)
          from = normalize_redirect_path(redirect.from, base_path, policy)
          to = normalize_redirect_path(redirect.to, base_path, policy)
          if from.empty? || to.empty?
            add_diagnostic(
              "invalid_redirect",
              "Redirect at index #{index} needs from and to",
              "site.redirects[#{index}]",
              { "index" => index },
            )
            return nil
          end
          if redirect_map.key?(from)
            add_diagnostic(
              "duplicate_redirect",
              "Duplicate redirect source '#{from}'",
              from,
              { "from" => from },
            )
            return nil
          end
          if @routes.any? { |route| route.path == from }
            add_diagnostic(
              "redirect_route_collision",
              "Redirect source '#{from}' collides with a site route",
              from,
              { "from" => from },
            )
          end
          redirect_map[from] = to
          reason = redirect.reason.to_s.strip
          SiteBundle::Redirect.new(
            from: from,
            to: to,
            status: redirect.status || 301,
            reason: reason.empty? ? "configured" : reason,
          )
        end

        def normalize_redirect_path(value, base_path, policy)
          raw = value.to_s.strip
          return "" if raw.empty?

          if raw.start_with?("/")
            return raw if base_path.empty?
            return raw if raw == base_path ||
              raw.start_with?("#{base_path}/")

            join_route(base_path, raw.sub(%r{\A/+}, ""),
                       trailing_slash: policy.trailing_slash)
          else
            rel, = route_paths(raw, effective_style(policy))
            join_route(base_path, rel,
                       trailing_slash: policy.trailing_slash)
          end
        end

        def validate_redirect_targets(result, redirect_map)
          route_paths = @routes.map(&:path)
          result.each do |redirect|
            next if route_paths.include?(redirect.to)
            next if redirect_map.key?(redirect.to)

            add_diagnostic(
              "unresolved_redirect_target",
              "Redirect from '#{redirect.from}' targets unknown route " \
              "'#{redirect.to}'",
              redirect.to,
              { "from" => redirect.from, "to" => redirect.to },
            )
          end
        end

        def detect_redirect_loops(redirect_map)
          reported = {}
          redirect_map.each_key do |start|
            chain = [start]
            current = redirect_map[start]
            while current && redirect_map.key?(current)
              if chain.include?(current)
                cycle = chain[chain.index(current)..] + [current]
                key = cycle.uniq.sort
                unless reported[key]
                  reported[key] = true
                  add_diagnostic(
                    "redirect_loop",
                    "Redirect loop: #{cycle.join(' -> ')}",
                    start,
                    { "chain" => cycle },
                  )
                end
                break
              end
              chain << current
              current = redirect_map[current]
            end
          end
        end

        def apply_route_aliases(redirects)
          redirects.each do |redirect|
            route = @routes.find { |item| item.path == redirect.to }
            next if route.nil? || route.aliases.include?(redirect.from)

            route.aliases << redirect.from
          end
        end

        def report_orphans(entries)
          entries.each do |collection_entry|
            id = collection_entry.node&.id.to_s
            next if @placed_node_ids[id]
            next if @diagnostics.any? do |diagnostic|
              diagnostic.code == "orphan_entry" &&
                diagnostic.subject == id
            end

            add_diagnostic(
              "orphan_entry",
              "Entry '#{id}' was not placed by layout '#{@layout.name}'",
              id,
              {
                "entry_id" => id,
                "layout" => @layout.name.to_s,
                "reason" => "not_placed_by_layout",
              },
            )
          end
        end

        # -- derived trees and indexes -----------------------------------

        def build_navigation(meta)
          base_id = @view.name.to_s.empty? ? "main" : @view.name.to_s
          title = meta.title.to_s.empty? ? "Navigation" : meta.title
          entries = @view_entries.reject do |entry|
            entry.omitted || navigation_hidden?(entry)
          end
          trees = [navigation_tree(base_id, title, nil, entries)]
          groups = entries.group_by { |entry| entry.variant.to_s }
            .reject { |variant, _| variant.empty? }
          if groups.length > 1 && variant_groups_share_identity?(groups)
            groups.each do |variant, group_entries|
              trees << navigation_tree(
                "#{base_id}-#{Collection::Graph.slug(variant)}",
                "#{title} (#{variant})",
                variant,
                group_entries,
              )
            end
          end
          trees
        end

        def navigation_hidden?(entry)
          return false if slice_payloads_mode? && !slice_entry?(entry)
          return false unless %w[section annex].include?(entry.node_type.to_s)
          return false unless entry.content&.html.to_s.strip.empty?

          title = entry.title.to_s
          title.match?(/\A[\w.-]+\z/) && title.match?(/[-_\d]/)
        end

        # Variant navigation trees are only meaningful when the groups are
        # alternative versions of the same nodes (for example translations).
        # Columns of unrelated documents with per-document editions must stay
        # in the single full navigation tree.
        def variant_groups_share_identity?(groups)
          seen = {}
          groups.any? do |_variant, group_entries|
            group_entries.any? do |entry|
              identity = entry.canonical_identity.to_s
              next false if identity.empty?
              next true if seen[identity]

              seen[identity] = true
              false
            end
          end
        end

        def navigation_tree(id, title, variant, entries)
          roots = {}
          entries_by_id = entries.to_h { |entry| [entry.id.to_s, entry] }
          entries.each do |entry|
            crumbs = entry.breadcrumb
            if crumbs.empty?
              crumbs = [Breadcrumb.new(
                id: entry.id, kind: entry.node_type, title: entry.title,
                route: entry.route
              )]
            end
            insert_navigation_crumbs(roots, crumbs, entries_by_id)
          end
          SiteBundle::NavigationTree.new(
            id: id,
            title: title,
            variant: variant,
            entries: roots.values.map { |node| navigation_entry(node) },
          )
        end

        def insert_navigation_crumbs(roots, crumbs, entries_by_id)
          children = roots
          crumbs.each do |crumb|
            node = (children[crumb.id] ||= {
              id: crumb.id,
              kind: crumb.kind,
              title: crumb.title,
              route: crumb.route,
              children: {},
            })
            node[:route] ||= crumb.route
            node[:title] ||= crumb.title
            node[:kind] ||= crumb.kind
            enrich_navigation_node(node, entries_by_id[crumb.id.to_s])
            children = node[:children]
          end
        end

        def enrich_navigation_node(node, entry)
          return if entry.nil?

          numbering = navigation_numbering(entry)
          node[:numbering] ||= numbering unless numbering.empty?
          copy_navigation_value(node, :description, entry.description)
          metadata = @collection_entry_by_node_id[entry.id.to_s]&.node&.metadata
          return unless metadata.is_a?(Hash)

          copy_navigation_metadata(node, :identifier,
                                   %w[docidentifier docidentifierx])
          copy_navigation_metadata(node, :doctype, %w[doctype])
          copy_navigation_metadata(node, :status, %w[status])
          copy_navigation_metadata(node, :edition, %w[edition])
          copy_navigation_metadata(node, :date, %w[revdate])
        end

        # Sections display the number printed in their rendered heading,
        # not the structural placeholder (1.6) computed from every ancestor.
        # Unnumbered sections (Introduction, Bibliography) show no number.
        def navigation_numbering(entry)
          kind = entry.node_type.to_s
          return entry.numbering.to_s unless %w[section annex].include?(kind)

          html = entry.content&.html.to_s
          return entry.numbering.to_s if html.empty?

          heading = html[/<h[12][^>]*>.*?<\/h[12]>/m]
          return entry.numbering.to_s if heading.nil?

          match = heading.match(
            /<span class="caption-label">(?:<span[^>]*>(.*?)<\/span>)?(.*?)<\/span>/m,
          )
          return "" if match.nil?

          label = "#{match[1]}#{match[2]}"
          label = label.gsub(/<[^>]+>/, " ").gsub(/\s+/, " ").strip
          label.sub(/\A(?:Appendix|Annex)\s*/i, "")
        end

        def copy_navigation_value(node, key, value)
          text = value.to_s
          return if text.empty?

          node[key] ||= text
        end

        def copy_navigation_metadata(node, key, metadata_keys)
          return unless node[key].to_s.empty?

          entry = @collection_entry_by_node_id[node[:id].to_s]
          metadata_keys.each do |metadata_key|
            value = entry&.node&.metadata_value(metadata_key)
            text = value.to_s
            next if text.empty?

            node[key] = text
            break
          end
        end

        def navigation_entry(node)
          SiteBundle::NavigationEntry.new(
            label: node[:title].to_s,
            title: node[:title],
            route: node[:route],
            kind: node[:kind],
            numbering: node[:numbering],
            description: node[:description],
            identifier: node[:identifier],
            doctype: node[:doctype],
            status: node[:status],
            edition: node[:edition],
            date: node[:date],
            children: node[:children].values.map do |child|
              navigation_entry(child)
            end,
          )
        end

        def build_variants
          Collection::Variant::FIELDS.filter_map do |field|
            variant_index(field)
          end
        end

        def variant_index(field)
          pairs = []
          seen = {}
          @placed_collection_entries.each do |collection_entry|
            node = collection_entry.node
            next if node.nil?

            value = node.variant_scope.public_send(field).to_s
            next if value.empty? || seen[value]

            route = @route_by_node_id[node.id.to_s]
            next if route.nil?

            seen[value] = true
            pairs << [value, route]
          end
          return nil if pairs.empty?

          default_value = pairs.find do |(value, _)|
            DEFAULT_VARIANT_VALUES.include?(value)
          end || pairs.first
          values = pairs.map do |(value, route)|
            SiteBundle::VariantValue.new(
              value: value,
              label: value,
              route: route,
              default: value == default_value.first,
              prerelease: prerelease_value?(value),
            )
          end
          SiteBundle::VariantIndex.new(
            name: field.to_s,
            label: field.to_s.split("_").map(&:capitalize).join(" "),
            values: values,
          )
        end

        def prerelease_value?(value)
          value.to_s.match?(
            /(?:\A|[^a-z])(pre|preview|draft|alpha|beta|rc|unstable|snapshot|nightly)(?:[^a-z]|\z)/i,
          )
        end

        def build_search
          documents = @view_entries.reject(&:omitted).map do |entry|
            search_document(entry)
          end
          SiteBundle::SearchIndex.new(
            documents: documents,
            facets: search_facets(documents),
          )
        end

        def search_document(entry)
          SiteBundle::SearchDocument.new(
            id: entry.id,
            route: entry.route,
            title: entry.title,
            kind: entry.node_type,
            variant: entry.variant,
            headings: entry.breadcrumb.filter_map(&:title).uniq,
            excerpt: entry.description,
            facets: search_document_facets(entry),
          )
        end

        def search_document_facets(entry)
          facets = {}
          facets["kind"] = [entry.node_type] unless entry.node_type.to_s.empty?
          facets["locale"] = [entry.locale] unless entry.locale.to_s.empty?
          facets["edition"] = [entry.edition] unless entry.edition.to_s.empty?
          facets["variant"] = [entry.variant] unless entry.variant.to_s.empty?
          facets["view"] = [@view.name.to_s] unless @view.name.to_s.empty?
          facets
        end

        def search_facets(documents)
          aggregate = {}
          documents.each do |document|
            document.facets.each do |key, values|
              (aggregate[key] ||= []).concat(Array(values))
            end
          end
          aggregate.transform_values { |values| values.uniq.sort }
        end

        # -- profiles and assets -----------------------------------------

        def build_profiles
          refs = []
          refs << convert_profile(@profile) if @profile
          Array(@option_profiles).each do |profile|
            refs << convert_profile(profile)
          end
          theme_ref = if @option_theme
                        convert_profile(@option_theme)
                      else
                        refs.find do |ref|
                          ref.kind.to_s == "theme"
                        end
                      end
          theme_ref ||= resolved_theme_ref
          if @site_profile && refs.none? { |ref| ref.kind.to_s == "site" }
            refs << site_profile_ref
          end
          profiles = refs.reject { |ref| ref.equal?(theme_ref) }
          [theme_ref, profiles]
        end

        def resolved_theme_ref
          settings = @site_profile&.theme
          return nil if settings.nil? && @theme_profile.nil?

          name = settings&.name.to_s
          name = @site_profile&.id.to_s if name.empty?
          name = @theme_profile&.extends.to_s if name.empty?
          SiteBundle::ThemeProfileRef.new(
            kind: "theme",
            name: name,
            version: @site_profile&.schema_version&.to_s,
            checksum: @theme_profile&.checksum || @site_profile&.checksum,
          )
        end

        def site_profile_ref
          name = @site_profile.id.to_s
          name = @profile&.name.to_s if name.empty?
          SiteBundle::ThemeProfileRef.new(
            kind: "site",
            name: name,
            version: @site_profile.schema_version&.to_s,
            checksum: @site_profile.checksum,
          )
        end

        def convert_profile(profile)
          return profile if profile.is_a?(SiteBundle::ThemeProfileRef)

          unless profile.respond_to?(:name)
            return SiteBundle::ThemeProfileRef.new(
              kind: "profile", name: profile.to_s,
            )
          end

          options = if profile.respond_to?(:options) &&
              profile.options.is_a?(Hash)
                      profile.options
                    else
                      {}
                    end
          checksum = options["checksum"] || options[:checksum]
          kind = profile.respond_to?(:kind) ? profile.kind.to_s : ""
          SiteBundle::ThemeProfileRef.new(
            kind: kind.empty? ? "profile" : kind,
            name: profile.name,
            version: profile.respond_to?(:version) ? profile.version : nil,
            checksum: checksum,
          )
        end

        def build_profile_assets
          seen = {}
          Array(@option_profile_assets).filter_map do |asset|
            build_profile_asset(asset, seen)
          end
        end

        def build_profile_asset(asset, seen)
          unless asset.respond_to?(:reference)
            add_diagnostic(
              "invalid_profile_asset",
              "Profile asset must be a Collection::ProfileAsset",
              asset.to_s,
            )
            return nil
          end
          reference = asset.reference.to_s.delete_prefix("./")
          output_path = "assets/profile/#{reference}"
          unless FileWriter.safe?(output_path)
            add_diagnostic(
              "invalid_profile_asset_path",
              "Profile asset path '#{reference}' is not a safe relative path",
              reference,
              { "path" => reference },
            )
            return nil
          end
          return nil if seen[output_path]

          seen[output_path] = true
          content = asset.content.to_s
          media_type = asset.media_type.to_s
          if media_type.empty?
            media_type = RenderHelpers.media_type_for(output_path)
          end
          ProfileAsset.new(
            path: output_path,
            source_ref: reference,
            role: asset.role,
            media_type: media_type,
            checksum: profile_asset_checksum(asset, content),
            size: asset.size || content.bytesize,
            content: content,
          )
        end

        def profile_asset_checksum(asset, content)
          checksum = asset.checksum.to_s
          checksum.empty? ? RenderHelpers.checksum(content) : checksum
        end

        def profile_asset_refs(profile_assets)
          profile_assets.map do |asset|
            SiteBundle::AssetRef.new(
              path: asset.path,
              kind: RenderHelpers.asset_kind(asset.path, asset.media_type),
              media_type: asset.media_type,
              checksum: asset.checksum,
              size: asset.size,
            )
          end
        end

        def build_theme_tokens(profile_assets)
          return nil if @site_profile.nil? && @theme_profile.nil?

          palette = @site_profile&.palette || palette_from_theme
          typography = @site_profile&.typography || typography_from_theme
          settings = @site_profile&.theme
          stylesheet_ref = theme_stylesheet_ref(settings)
          logo = profile_logo
          SiteBundle::ThemeTokens.new(
            theme_name: theme_name(settings),
            profile_name: @site_profile&.id,
            default_mode: settings&.default_mode,
            modes: settings&.modes || [],
            font_url: typography&.font_url,
            stylesheet: theme_asset_path(profile_assets, stylesheet_ref),
            stylesheet_source: settings&.stylesheet_source,
            logo: theme_asset_path(profile_assets, logo&.file.to_s),
            logo_alt: logo&.alt,
            palette: palette,
            typography: typography,
            css_variables: theme_css_variables(palette, typography),
          )
        end

        def profile_logo
          brand = @site_profile&.brand
          brand&.logo
        end

        def theme_name(settings)
          name = settings&.name.to_s
          name = @site_profile&.id.to_s if name.empty?
          name = @theme_profile&.extends.to_s if name.empty?
          name.empty? ? nil : name
        end

        def theme_stylesheet_ref(settings)
          reference = settings&.stylesheet.to_s.strip
          if reference.empty?
            reference = @site_profile&.profiles&.stylesheet.to_s.strip
          end
          reference
        end

        def theme_asset_path(profile_assets, reference)
          text = reference.to_s.strip
          return nil if text.empty?

          asset = profile_assets.find { |item| item.source_ref == text }
          asset&.path
        end

        def palette_from_theme
          return nil if @theme_profile.nil?

          Collection::SiteProfile::Palette.new(
            primary: @theme_profile.primary,
            accent: @theme_profile.accent,
            accent_deep: @theme_profile.accent_deep,
            primary_light: @theme_profile.primary_light,
            accent_light: @theme_profile.accent_light,
            warm: @theme_profile.warm,
            warm_light: @theme_profile.warm_light,
            gradient: @theme_profile.gradient,
          )
        end

        def typography_from_theme
          return nil if @theme_profile.nil?

          Collection::SiteProfile::Typography.new(
            font_body: @theme_profile.font_body,
            font_sans: @theme_profile.font_sans,
            font_mono: @theme_profile.font_mono,
            font_url: @theme_profile.font_url,
          )
        end

        def theme_css_variables(palette, typography)
          variables = {}
          add_palette_variables(variables, palette)
          add_typography_variables(variables, typography)
          variables
        end

        def add_palette_variables(variables, palette)
          return if palette.nil?

          Collection::SiteProfile::Palette::NAMES.each do |name|
            value = palette.public_send(name).to_s.strip
            next if value.empty?

            key = name.to_s.tr("_", "-")
            variables["--site-color-#{key}"] = value
          end
        end

        def add_typography_variables(variables, typography)
          return if typography.nil?

          {
            "body" => [typography.font_body, "system-ui, sans-serif"],
            "sans" => [typography.font_sans, "system-ui, sans-serif"],
            "mono" => [typography.font_mono, "ui-monospace, monospace"],
          }.each do |name, (family, fallback)|
            text = family.to_s.strip
            next if text.empty?

            variables["--site-font-#{name}"] = css_font_family(text, fallback)
          end
        end

        def css_font_family(family, fallback)
          clean = family.gsub(/["\\]/, "")
          "\"#{clean}\", #{fallback}"
        end

        def normalize_assets(extra_assets = [])
          refs = []
          seen = {}
          (Array(@option_assets) + Array(@content_assets) +
            Array(extra_assets)).each do |asset|
            unless asset.is_a?(SiteBundle::AssetRef)
              add_diagnostic(
                "invalid_asset",
                "Asset must be a SiteBundle::AssetRef",
                asset.to_s,
              )
              next
            end
            path = asset.path.to_s
            unless FileWriter.safe?(path)
              add_diagnostic(
                "invalid_asset_path",
                "Asset path '#{path}' is not a safe relative path",
                path,
                { "path" => path },
              )
              next
            end
            next if seen[path]

            seen[path] = true
            refs << asset
          end
          refs
        end

        # -- auxiliary artifacts -----------------------------------------

        def build_sitemap(meta)
          entries = @routes.map do |route|
            SitemapEntry.new(
              path: route.path,
              url: absolute_url(meta.base_url, route.path,
                                base_path: meta.base_path),
              alternates: route.alternates,
            )
          end
          Sitemap.new(base_url: meta.base_url, entries: entries)
        end

        def build_robots(meta, base_path)
          sitemap_path = join_route(base_path, "sitemap.xml")
          Robots.new(
            user_agent: "*",
            allow: ["/"],
            disallow: [],
            sitemap_url: absolute_url(meta.base_url, sitemap_path,
                                      base_path: base_path.empty? ? nil : base_path),
          )
        end

        def build_not_found(base_path, policy)
          route_rel, file_rel = route_paths("404.html", effective_style(policy))
          label = @site_profile&.labels&.not_found.to_s.strip
          NotFound.new(
            route: join_route(base_path, route_rel,
                              trailing_slash: policy.trailing_slash),
            file_path: file_rel,
            title: label.empty? ? "Not found" : label,
            description: "The requested page was not found.",
          )
        end

        def build_structured_data(meta)
          StructuredData.new(
            context: "https://schema.org",
            schema_type: "WebSite",
            name: meta.site_name || meta.title,
            url: meta.base_url.to_s.empty? ? nil : meta.base_url,
            description: meta.description,
            in_language: meta.language,
            keywords: meta.keywords,
          )
        end
      end
    end
  end
end
