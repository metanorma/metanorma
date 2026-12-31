# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # End-to-end site pipeline: loads a static RenderingConfiguration and a
      # collection Graph, resolves one or more site outputs by name or kind,
      # validates the selected view/layout/profile/destination, builds the
      # canonical SiteModel through SiteModel::Builder, and runs the matching
      # serializer (site-spa or site-static). Every stage reports typed
      # diagnostics; errors stop the run before any file is written.
      class Pipeline
        SUPPORTED_KINDS = %w[site-spa site-static pdf document].freeze
        SCHEMA_VERSION = "1"
        PACKAGE_ROOT = File.expand_path("../../../..", __dir__).freeze

        # One output's plan or build result in the machine-readable summary.
        class OutputSummary < Lutaml::Model::Serializable
          attribute :name, :string
          attribute :kind, :string
          attribute :view, :string
          attribute :layout, :string
          attribute :profile, :string
          attribute :destination, :string
          attribute :status, :string, default: "planned"
          attribute :entry_count, :integer
          attribute :route_count, :integer
          attribute :file_count, :integer
          attribute :routes, :string, collection: true, default: -> { [] }
          attribute :files, :string, collection: true, default: -> { [] }
          attribute :transforms, :string, collection: true,
                                          default: -> { [] }
          attribute :transform_diagnostics, Diagnostic, collection: true,
                                                        default: -> { [] }
          attribute :diagnostics, Diagnostic, collection: true,
                                              default: -> { [] }

          yaml do
            map "name", to: :name
            map "kind", to: :kind, render_nil: false
            map "view", to: :view, render_nil: false
            map "layout", to: :layout, render_nil: false
            map "profile", to: :profile, render_nil: false
            map "destination", to: :destination, render_nil: false
            map "status", to: :status
            map "entry_count", to: :entry_count, render_nil: false
            map "route_count", to: :route_count, render_nil: false
            map "file_count", to: :file_count, render_nil: false
            map "routes", to: :routes, render_empty: true
            map "files", to: :files, render_empty: true
            map "transforms", to: :transforms, render_empty: true
            map "transform_diagnostics", to: :transform_diagnostics,
                                         render_empty: true
            map "diagnostics", to: :diagnostics, render_empty: true
          end

          json do
            map "name", to: :name
            map "kind", to: :kind, render_nil: false
            map "view", to: :view, render_nil: false
            map "layout", to: :layout, render_nil: false
            map "profile", to: :profile, render_nil: false
            map "destination", to: :destination, render_nil: false
            map "status", to: :status
            map "entry_count", to: :entry_count, render_nil: false
            map "route_count", to: :route_count, render_nil: false
            map "file_count", to: :file_count, render_nil: false
            map "routes", to: :routes, render_empty: true
            map "files", to: :files, render_empty: true
            map "transforms", to: :transforms, render_empty: true
            map "transform_diagnostics", to: :transform_diagnostics,
                                         render_empty: true
            map "diagnostics", to: :diagnostics, render_empty: true
          end

          def errors
            diagnostics.select(&:error?)
          end

          def error_codes
            errors.map(&:code)
          end

          def valid?
            diagnostics.none?(&:error?) && status.to_s != "failed"
          end
        end

        # Machine-readable result summary of a plan or build run.
        class Summary < Lutaml::Model::Serializable
          attribute :schema_version, :string, default: SCHEMA_VERSION
          attribute :valid, :boolean, default: false
          attribute :collection, :string
          attribute :edition, :string
          attribute :outputs, OutputSummary, collection: true,
                                             default: -> { [] }
          attribute :transforms, :string, collection: true,
                                          default: -> { [] }
          attribute :transform_diagnostics, Diagnostic, collection: true,
                                                        default: -> { [] }
          attribute :diagnostics, Diagnostic, collection: true,
                                              default: -> { [] }

          yaml do
            map "schema_version", to: :schema_version
            map "valid", to: :valid
            map "collection", to: :collection, render_nil: false
            map "edition", to: :edition, render_nil: false
            map "outputs", to: :outputs, render_empty: true
            map "transforms", to: :transforms, render_empty: true
            map "transform_diagnostics", to: :transform_diagnostics,
                                         render_empty: true
            map "diagnostics", to: :diagnostics, render_empty: true
          end

          json do
            map "schema_version", to: :schema_version
            map "valid", to: :valid
            map "collection", to: :collection, render_nil: false
            map "edition", to: :edition, render_nil: false
            map "outputs", to: :outputs, render_empty: true
            map "transforms", to: :transforms, render_empty: true
            map "transform_diagnostics", to: :transform_diagnostics,
                                         render_empty: true
            map "diagnostics", to: :diagnostics, render_empty: true
          end

          def valid?
            valid == true && diagnostics.none?(&:error?)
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

          def output(name)
            outputs.find { |item| item.name.to_s == name.to_s }
          end
        end

        # Result of a build run: the summary plus the in-memory emit results
        # and SiteModel per output.
        class BuildResult
          attr_reader :summary, :emit_results, :models

          def initialize(summary:, emit_results: {}, models: {})
            @summary = summary
            @emit_results = emit_results
            @models = models
          end

          def valid?
            summary.valid?
          end

          def diagnostics
            summary.diagnostics
          end

          def errors
            summary.errors
          end

          def error_codes
            summary.error_codes
          end

          def outputs
            summary.outputs
          end

          def output(name)
            summary.output(name)
          end

          def emit_result(name)
            emit_results[name.to_s]
          end

          def model(name)
            models[name.to_s]
          end

          def files
            emit_results.values.flat_map(&:files)
          end
        end

        attr_reader :configuration, :root, :config_root

        class << self
          # rubocop:disable Metrics/ParameterLists
          def load(config_path: nil, graph_path: nil, configuration: nil,
                   graph: nil, root: nil, builder_options: {},
                   serializer_options: {}, source_roots: {},
                   compile: false, compile_dir: nil, compile_flavor: nil,
                   compile_force: false, compile_cache: true,
                   compile_options: {})
            diagnostics = []
            config_file = resolve_config_path(config_path, root)
            config_root = config_file ? File.dirname(config_file) : nil

            config = configuration
            if config.nil? && config_file
              result = ConfigurationLoader.load_file(config_file)
              diagnostics.concat(result.diagnostics)
              config = result.configuration if result.valid?
            end

            base_root = if root.nil?
                          infer_root(config, config_root,
                                     source_roots: source_roots)
                        else
                          File.expand_path(root.to_s)
                        end

            graph_object = graph
            if graph_object.nil? && graph_path
              graph_file = resolve_graph_path(graph_path, base_root, config_root)
              result = GraphLoader.load_file(graph_file)
              diagnostics.concat(result.diagnostics)
              graph_object = result.graph
            end

            if graph_object.nil? && config && graph_path.nil?
              graph_object, mat_diags = materialize_graph(
                config, base_root, config_root: config_root,
                                   source_roots: source_roots
              )
              diagnostics.concat(mat_diags)
            end

            compile_config = if compile && graph_object
              {
                compile_dir: compile_dir,
                flavor: compile_flavor,
                force: compile_force,
                cache: compile_cache,
                options: compile_options,
              }
            end

            new(
              configuration: config,
              graph: graph_object,
              root: base_root,
              config_root: config_root,
              diagnostics: diagnostics,
              builder_options: builder_options,
              serializer_options: serializer_options,
              compile_config: compile_config,
            )
          end

          alias from_files load
          # rubocop:enable Metrics/ParameterLists

          # rubocop:disable Metrics/ParameterLists
          def compile_sources(graph, base_root, builder_options: {},
                              compile_dir: nil, flavor: nil, force: false,
                              cache: true, options: {})
            compiler = SourceCompiler.new(
              graph: graph,
              compile_dir: compile_dir || default_compile_dir(base_root),
              flavor: flavor,
              force: force,
              cache: cache,
              compile_options: options,
            )
            result = compiler.compile
            merged = (builder_options || {}).dup
            merged[:payloads] = result.payloads.merge(merged[:payloads] || {})
            merged[:payload_roots] =
              result.payload_roots.merge(merged[:payload_roots] || {})
            merged[:presentation_xmls] =
              compile_presentation_xmls(result.compiled)
                .merge(merged[:presentation_xmls] || {})
            [merged, result.diagnostics]
          end

          # rubocop:enable Metrics/ParameterLists

          def compile_presentation_xmls(compiled)
            fields = %w[ref node]
            Array(compiled).each_with_object({}) do |entry, map|
              xml = entry["presentation_xml"] || entry[:presentation_xml]
              next if xml.to_s.empty?

              fields.each do |field|
                key = entry[field] || entry[field.to_sym]
                map[key.to_s] = xml.to_s unless key.to_s.empty?
              end
            end
          end

          def default_compile_dir(base_root)
            File.join(base_root.to_s.empty? ? Dir.pwd : base_root.to_s,
                      "build", "compiled")
          end

          def materialize_graph(config, root, config_root: nil,
                                source_roots: {})
            overrides = normalize_source_roots(source_roots)
            diagnostics = []
            graphs = []
            Array(config.sources).each do |source|
              adapter_class = SourceAdapter.for(source.adapter)
              if adapter_class.nil?
                diagnostics << Diagnostic.new(
                  code: "unknown_source_adapter",
                  severity: "error",
                  message: "Source '#{source.name}' uses unknown adapter " \
                           "'#{source.adapter}'",
                  subject: source.name.to_s,
                  details: { "adapter" => source.adapter.to_s },
                )
                next
              end
              effective_root = source_root_path(
                source, root, config_root: config_root,
                              override: overrides[source.name.to_s]
              )
              if effective_root.nil?
                diagnostics << source_root_missing(source)
                next
              end
              unless valid_source_root?(effective_root)
                diagnostics << source_root_not_found(source, effective_root)
                next
              end
              result = adapter_class.new(
                root: effective_root,
                options: (source.options || {}).transform_keys(&:to_s),
              ).materialize
              diagnostics.concat(result.diagnostics)
              graphs << result.graph if result.graph
            end
            graph = merge_graphs(graphs, diagnostics)
            graph = apply_graph_metadata(graph, config) if graph
            [graph, dedupe_diagnostics(diagnostics)]
          end

          def normalize_source_roots(source_roots)
            hash = source_roots.is_a?(Hash) ? source_roots : {}
            hash.each_with_object({}) do |(key, value), result|
              next if key.to_s.strip.empty? || value.to_s.strip.empty?

              result[key.to_s] = value.to_s
            end
          end

          def source_root_missing(source)
            Diagnostic.new(
              code: "source_root_missing",
              severity: "error",
              message: "Source '#{source.name}' has no local root; supply " \
                       "a source root override for #{source.url}" \
                       "#{"@#{source.ref}" unless source.ref.to_s.empty?}",
              subject: source.name.to_s,
              details: {
                "source" => source.name.to_s,
                "url" => source.url.to_s,
                "ref" => source.ref.to_s,
                "credentials_ref" => source.credentials_ref.to_s,
              },
            )
          end

          def source_root_not_found(source, root)
            Diagnostic.new(
              code: "source_root_not_found",
              severity: "error",
              message: "Source '#{source.name}' root '#{root}' is not a " \
                       "directory",
              subject: source.name.to_s,
              details: {
                "source" => source.name.to_s,
                "root" => root.to_s,
              },
            )
          end

          def valid_source_root?(root)
            File.directory?(root.to_s)
          end

          def apply_graph_metadata(graph, config)
            metadata = (graph.metadata || {}).dup
            collection = config.collection.to_s
            if !collection.empty? && metadata["collection"].to_s.empty?
              metadata["collection"] = collection
            end
            edition = config.edition.to_s
            if !edition.empty? && metadata["edition"].to_s.empty?
              metadata["edition"] = edition
            end
            graph.metadata = metadata
            graph
          end

          def dedupe_diagnostics(diagnostics)
            seen = {}
            diagnostics.each_with_object([]) do |diagnostic, result|
              key = [diagnostic.code.to_s, diagnostic.subject.to_s,
                     diagnostic.message.to_s]
              next if seen[key]

              seen[key] = true
              result << diagnostic
            end
          end

          private

          # Resolves a configuration file path. Relative paths are looked up
          # under an explicit root first, then the working directory.
          def resolve_config_path(config_path, root)
            return nil if config_path.nil?

            path = config_path.to_s
            return File.expand_path(path) if absolute_path?(path)

            candidates = []
            candidates << File.expand_path(path, root.to_s) unless root.to_s.empty?
            candidates << File.expand_path(path)
            candidates.find { |candidate| File.file?(candidate) } ||
              candidates.last
          end

          # Resolves a graph document path relative to an explicit root or
          # the configuration directory, falling back to the working
          # directory. Explicit absolute paths are used verbatim.
          def resolve_graph_path(graph_path, root, config_root)
            path = graph_path.to_s
            return File.expand_path(path) if absolute_path?(path)

            bases = [root, config_root].compact.map(&:to_s)
              .reject(&:empty?).uniq
            bases.each do |base|
              candidate = File.expand_path(path, base)
              return candidate if File.file?(candidate)
            end
            candidate = File.expand_path(path)
            return candidate if File.file?(candidate)

            File.expand_path(path, bases.first || Dir.pwd)
          end

          # When the configuration lives in a nested directory (for example
          # collection-graph/config/smol.yml) its sources may declare a root
          # "." meaning the repository root above the configuration
          # directory. Resolve the effective pipeline root from the source
          # artifacts so destinations and relative paths share that root.
          def infer_root(config, config_root, source_roots: {})
            return config_root if config.nil? || config_root.nil?

            overrides = normalize_source_roots(source_roots)
            expanded_config_root = File.expand_path(config_root)
            Array(config.sources).each do |source|
              # A source whose local root is supplied as an override must
              # not drag the pipeline root into the source checkout.
              next unless overrides[source.name.to_s].nil?

              candidate = source_root_path(
                source, config_root, config_root: config_root
              )
              next if candidate.to_s.empty?
              next if File.expand_path(candidate) == expanded_config_root

              return candidate
            end
            config_root
          end

          def source_root_path(source, root, config_root: nil, override: nil)
            unless override.to_s.strip.empty?
              base = config_root.to_s.empty? ? root.to_s : config_root.to_s
              base = Dir.pwd if base.empty?
              return File.expand_path(override.to_s, base)
            end
            if source.root.to_s.strip.empty? && !source.url.to_s.strip.empty?
              return nil
            end

            raw = source.root.to_s
            raw = "." if raw.empty?
            return File.expand_path(raw) if absolute_path?(raw)

            bases = source_root_bases(root, config_root)
            bases.each do |base|
              candidate = File.expand_path(raw, base)
              next unless File.directory?(candidate)

              return candidate if source_artifact?(source, candidate)
            end
            File.expand_path(raw, bases.first || Dir.pwd)
          end

          # When the pipeline root is derived from the configuration file
          # directory, a source root declared "." may refer to the
          # repository root above a nested config directory (for example
          # collection-graph/config/smol.yml in a collection repository).
          # Search the configuration directory and its ancestors for the
          # declared source artifact instead of assuming the config
          # directory itself is the source root.
          def source_root_bases(root, config_root)
            base = root.to_s.empty? ? (config_root || Dir.pwd) : root.to_s
            expanded = File.expand_path(base)
            roots = [expanded]
            return roots if config_root.to_s.empty?
            return roots unless expanded == File.expand_path(config_root)

            current = expanded
            loop do
              parent = File.dirname(current)
              break if parent == current

              current = parent
              roots << current
            end
            roots
          end

          def source_artifact?(source, base)
            options = (source.options || {}).transform_keys(&:to_s)
            candidates = []
            %w[manifest manifest_file graph graph_file].each do |key|
              value = options[key].to_s
              candidates << value unless value.empty?
            end
            if candidates.any? do |relative|
                 File.file?(File.expand_path(relative, base))
               end
              return true
            end

            %w[
              collection-graph.yaml collection-graph.yml collection-graph.json
              model/collection-graph.yaml model/collection-graph.yml
              model/collection-graph.json
            ].any? { |relative| File.file?(File.expand_path(relative, base)) }
          end

          def absolute_path?(path)
            path.start_with?("/") || path.match?(/\A[A-Za-z]:[\\\/]/)
          end

          def merge_graphs(graphs, diagnostics)
            return nil if graphs.empty?

            merged = graphs.first
            graphs[1..].each do |other|
              result = merged.merge(other)
              diagnostics.concat(result.diagnostics)
              merged = result.graph
            end
            merged
          end
        end

        def initialize(configuration: nil, graph: nil, root: nil,
                       config_root: nil, diagnostics: [],
                       builder_options: {}, serializer_options: {},
                       compile_config: nil)
          @configuration = configuration
          @graph = graph
          @root = root
          @config_root = if config_root.to_s.empty?
                           nil
                         else
                           File.expand_path(config_root.to_s)
                         end
          @load_diagnostics = diagnostics || []
          @builder_options = (builder_options || {}).transform_keys(&:to_sym)
          @active_builder_options = @builder_options
          @serializer_options = (serializer_options || {}).transform_keys(&:to_sym)
          @compile_config = compile_config
          @models_cache = {}
          @link_routes_cache = {}
          @route_index_cache = {}
        end

        def validate
          diagnostics = global_diagnostics
          diagnostics.concat(profile_validation_diagnostics)
          diagnostics.concat(unsupported_output_kind_diagnostics)
          ValidationResult.new(
            diagnostics: self.class.dedupe_diagnostics(diagnostics),
          )
        end

        # The collection graph after all declared transforms have run. The
        # caller-provided graph is never mutated.
        def graph
          effective_graph
        end

        # The graph supplied to the pipeline before transforms were applied.
        def source_graph
          @graph
        end

        def effective_graph
          prepare_transforms.graph || @graph
        end

        # Resolve outputs by name or kind. Without a selector, all declared
        # outputs are returned.
        def resolve_outputs(output: nil, name: nil, kind: nil)
          targets, diagnostics, = resolve_targets(
            output: output, name: name, kind: kind,
          )
          { outputs: targets, diagnostics: diagnostics }
        end

        # Resolve views, layouts, profiles, destinations and routes without
        # writing artifacts. Returns a machine-readable Summary.
        def plan(output: nil, name: nil, kind: nil)
          evaluate(
            mode: :plan, output: output, name: name, kind: kind,
          ).summary
        end

        alias plan_all plan

        # Build and emit one or more outputs. On any validation, model or
        # emit error nothing is written. Returns a BuildResult whose summary
        # is serializable as JSON/YAML.
        def build(output: nil, name: nil, kind: nil, destination_root: nil,
                  write: true)
          evaluate(
            mode: :build,
            output: output,
            name: name,
            kind: kind,
            destination_root: destination_root,
            write: write,
          )
        end

        alias build_all build

        private

        def evaluate(mode:, output: nil, name: nil, kind: nil,
                     destination_root: nil, write: true)
          diagnostics = global_diagnostics
          targets, target_diagnostics, explicit = resolve_targets(
            output: output, name: name, kind: kind,
          )
          diagnostics.concat(target_diagnostics)
          diagnostics = self.class.dedupe_diagnostics(diagnostics)

          emits = {}
          models = {}
          @stream_serializers = {}
          @active_builder_options = @builder_options
          @payload_root_map = nil
          if @compile_config && targets.any? &&
              diagnostics.none?(&:error?)
            compiled_options, compile_diagnostics = compile_for_targets(targets)
            diagnostics.concat(compile_diagnostics)
            diagnostics = self.class.dedupe_diagnostics(diagnostics)
            @active_builder_options = merge_compile_options(compiled_options)
          end

          if diagnostics.any?(&:error?) || targets.empty?
            summaries = targets.map do |output_config|
              base_summary(output_config, status: "failed")
            end
            return finish_result(diagnostics, summaries, emits, models)
          end

          summaries = []
          failed = false
          stream = mode == :build && write == true
          targets.each do |output_config|
            summary, model, emit = evaluate_target(
              output_config, mode, explicit: explicit, stream: stream
            )
            summaries << summary
            diagnostics.concat(summary.diagnostics)
            if model
              models[summary.name.to_s] = model
            end
            emits[summary.name.to_s] = emit if emit
            failed ||= summary.error_codes.any? ||
              summary.status.to_s == "failed"
          end

          diagnostics = self.class.dedupe_diagnostics(diagnostics)
          valid = !failed && diagnostics.none?(&:error?)

          if mode == :build && valid && write
            write_failure = write_outputs(
              targets, emits, destination_root, summaries: summaries
            )
            if write_failure
              diagnostics << write_failure
              diagnostics = self.class.dedupe_diagnostics(diagnostics)
              valid = false
            end
          end

          finalize_statuses(summaries, mode, valid, write)
          finish_result(diagnostics, summaries, emits, models)
        end

        def finish_result(diagnostics, summaries, emits, models)
          valid = diagnostics.none?(&:error?) &&
            summaries.none? { |summary| summary.status.to_s == "failed" }
          summary = Summary.new(
            schema_version: SCHEMA_VERSION,
            valid: valid,
            collection: @configuration&.collection,
            edition: @configuration&.edition,
            outputs: summaries,
            transforms: executed_transform_names,
            transform_diagnostics: transform_report_diagnostics,
            diagnostics: diagnostics,
          )
          BuildResult.new(
            summary: summary,
            emit_results: emits,
            models: models,
          )
        end

        def finalize_statuses(summaries, mode, valid, write)
          summaries.each do |summary|
            next if summary.status.to_s == "skipped"

            summary.status = if !valid
                               "failed"
                             elsif mode == :build && write
                               "emitted"
                             else
                               "planned"
                             end
          end
        end

        def global_diagnostics
          list = @load_diagnostics.dup
          if @configuration.nil?
            unless list.any? { |item| config_load_codes.include?(item.code.to_s) }
              list << diagnostic(
                "missing_configuration",
                "Pipeline has no rendering configuration",
                "configuration",
              )
            end
          else
            list.concat(@configuration.validate.diagnostics)
          end

          prepared = prepare_transforms
          list.concat(prepared.diagnostics)

          graph_for_validation = prepared.graph || @graph
          if graph_for_validation.nil?
            unless list.any? { |item| graph_load_codes.include?(item.code.to_s) }
              list << diagnostic(
                "missing_graph",
                "Pipeline has no collection graph",
                "graph",
              )
            end
          else
            list.concat(graph_for_validation.validate.diagnostics)
          end
          self.class.dedupe_diagnostics(list)
        end

        def prepare_transforms
          signature = transform_signature
          if @prepared_transforms &&
              @prepared_transform_signature == signature
            return @prepared_transforms
          end

          @prepared_transform_signature = signature
          @prepared_transforms = if @configuration.nil? || @graph.nil?
                                   TransformRunner::Result.new(
                                     graph: @graph, diagnostics: [],
                                     transforms: []
                                   )
                                 else
                                   TransformRunner.new(
                                     references: @configuration.transforms,
                                     graph: @graph,
                                     bases: transform_bases,
                                   ).call
                                 end
        end

        def transform_signature
          [
            @graph&.object_id,
            Array(@configuration&.transforms).map do |reference|
              [
                reference.name.to_s,
                reference.version.to_s,
                reference.file.to_s,
                (reference.parameters || {}).to_a
                  .map { |key, value| [key.to_s, value] },
              ]
            end,
          ]
        end

        def transform_bases
          [@config_root, @root, PACKAGE_ROOT, Dir.pwd]
            .compact.map(&:to_s).reject(&:empty?).uniq
        end

        def executed_transform_names
          Array(prepare_transforms.transforms)
        end

        def transform_report_diagnostics
          self.class.dedupe_diagnostics(prepare_transforms.diagnostics || [])
        end

        def config_load_codes
          %w[configuration_not_found invalid_configuration
             unsupported_config_format]
        end

        def graph_load_codes
          %w[graph_not_found invalid_graph missing_graph_document]
        end

        def resolve_targets(output: nil, name: nil, kind: nil)
          return [[], [], false] if @configuration.nil?

          list = @configuration.outputs || []
          reference = output.nil? ? name : output
          if reference.nil? && kind.to_s.empty?
            return [list, [], false]
          end

          diagnostics = []
          selected = if reference.is_a?(OutputConfig)
                       resolve_output_object(reference, kind, diagnostics)
                     else
                       resolve_reference(reference, kind, list, diagnostics)
                     end
          [[selected].compact, diagnostics, true]
        end

        def resolve_output_object(output_config, kind, diagnostics)
          if !kind.to_s.empty? && output_config.kind.to_s != kind.to_s
            diagnostics << output_kind_mismatch(
              output_config.name, output_config.kind, kind
            )
            return nil
          end
          output_config
        end

        def resolve_reference(reference, kind, list, diagnostics)
          reference = reference.to_s
          if !reference.empty?
            match = match_by_name(reference, kind, list, diagnostics)
            return match unless match == :not_found

            return match_by_kind(reference, kind, list, diagnostics)
          end
          return nil if kind.to_s.empty?

          match_by_kind(kind.to_s, kind, list, diagnostics)
        end

        def match_by_name(reference, kind, list, diagnostics)
          matches = list.select { |item| item.name.to_s == reference }
          return :not_found if matches.empty?
          return resolve_output_object(matches.first, kind, diagnostics) if
            matches.length == 1

          diagnostics << ambiguous_output_diagnostic(reference, matches)
          nil
        end

        def match_by_kind(kind_value, expected_kind, list, diagnostics)
          matches = list.select { |item| item.kind.to_s == kind_value }
          if matches.empty?
            diagnostics << diagnostic(
              "unresolved_output",
              "Output reference '#{kind_value}' is not declared in the " \
              "configuration",
              kind_value,
              { "output" => kind_value },
            )
            return nil
          end
          if matches.length > 1
            diagnostics << ambiguous_output_diagnostic(kind_value, matches)
            return nil
          end
          if !expected_kind.to_s.empty? &&
              matches.first.kind.to_s != expected_kind.to_s
            diagnostics << output_kind_mismatch(
              matches.first.name, matches.first.kind, expected_kind
            )
            return nil
          end
          matches.first
        end

        def ambiguous_output_diagnostic(reference, matches)
          diagnostic(
            "ambiguous_output",
            "Output reference '#{reference}' matches multiple outputs: " \
            "#{matches.map(&:name).join(', ')}",
            reference.to_s,
            {
              "output" => reference.to_s,
              "candidates" => matches.map { |item| item.name.to_s },
            },
          )
        end

        def output_kind_mismatch(name, actual, expected)
          diagnostic(
            "output_kind_mismatch",
            "Output '#{name}' has kind '#{actual}', not '#{expected}'",
            name.to_s,
            {
              "output" => name.to_s,
              "kind" => actual.to_s,
              "expected" => expected.to_s,
            },
          )
        end

        def unsupported_output_kind_diagnostics
          return [] if @configuration.nil?

          Array(@configuration.outputs).filter_map do |output|
            kind = output.kind.to_s
            next if SUPPORTED_KINDS.include?(kind) || kind.empty?

            diagnostic(
              "unsupported_output_kind",
              "Output '#{output.name}' has kind '#{kind}' with no site " \
              "serializer",
              output.name.to_s,
              {
                "output" => output.name.to_s,
                "kind" => kind,
                "supported" => SUPPORTED_KINDS,
              },
            )
          end
        end

        def compile_for_targets(targets)
          graph = effective_graph
          nodes = selected_document_nodes(targets, graph)
          nodes = nodes.reject { |node| supplied_payload?(node) }
          return [{}, []] if graph.nil? || nodes.empty?

          key = compile_cache_key(nodes)
          @compile_results ||= {}
          return @compile_results[key] if @compile_results.key?(key)

          compiler = SourceCompiler.new(
            graph: graph,
            compile_dir: @compile_config[:compile_dir] ||
              self.class.default_compile_dir(@root),
            flavor: @compile_config[:flavor],
            force: @compile_config[:force] == true,
            cache: @compile_config[:cache] != false,
            compile_options: @compile_config[:options] || {},
            nodes: nodes,
          )
          result = compiler.compile
          @compile_results[key] = [
            {
              payloads: result.payloads,
              payload_roots: result.payload_roots,
              presentation_xmls: self.class.compile_presentation_xmls(
                result.compiled,
              ),
            },
            result.diagnostics,
          ]
        end

        # A document whose payload model was already supplied (a resolved
        # document model in the builder options) is not compiled again from
        # its source files.
        def supplied_payload?(node)
          payloads = @builder_options[:payloads] ||
            @builder_options["payloads"]
          return false unless payloads.is_a?(Hash)

          ref = node.payload&.ref.to_s
          keys = [node.id.to_s]
          keys << ref unless ref.empty?
          keys << ref.split("#", 2).first unless ref.empty?
          keys.any? do |key|
            !key.empty? && !payloads[key].nil?
          end
        end

        # Compiling a document reads its sources and parses them into the
        # presentation model; the result is reused across the emissions of
        # the same selected documents (plan then build, repeated outputs).
        def compile_cache_key(nodes)
          [nodes.map { |node| node.id.to_s }, @compile_config]
        end

        def selected_document_nodes(targets, graph)
          return [] if graph.nil? || @configuration.nil?

          selected_ids = {}
          selected_refs = {}
          scope = GraphScope.new(
            graph,
            collection: @configuration.collection,
            edition: @configuration.edition,
          )
          targets.each do |output_config|
            view = @configuration.view(output_config.view)
            next if view.nil?

            view.entries(scope).each do |entry|
              node = entry.node
              next if node.nil?

              selected_ids[node.id.to_s] = true if node.kind.to_s == "document"
              ref = node.payload&.ref.to_s.split("#", 2).first.to_s
              selected_refs[ref] = true unless ref.empty?
            end
          end
          graph.nodes.select do |node|
            next false unless node.kind.to_s == "document"

            selected_ids[node.id.to_s] ||
              selected_refs[node.payload&.ref.to_s.split("#", 2).first.to_s]
          end
        end

        def merge_compile_options(compiled_options)
          merged = @builder_options.dup
          merged[:payloads] = (compiled_options[:payloads] || {})
            .merge(merged[:payloads] || {})
          merged[:payload_roots] = (compiled_options[:payload_roots] || {})
            .merge(merged[:payload_roots] || {})
          merged[:presentation_xmls] =
            (compiled_options[:presentation_xmls] || {})
              .merge(merged[:presentation_xmls] || {})
          merged
        end

        def evaluate_target(output_config, mode, explicit:, stream: false)
          kind = output_config.kind.to_s
          unless SUPPORTED_KINDS.include?(kind)
            return evaluate_unsupported_kind(output_config, kind, explicit)
          end

          view, layout, profile, resolution, diagnostics =
            target_context(output_config)
          if diagnostics.any?(&:error?)
            failed = base_summary(
              output_config,
              status: "failed",
              diagnostics: diagnostics,
            )
            return [failed, nil, nil]
          end

          model = site_model_for(
            output_config, view, layout, profile, resolution
          )
          summary = target_summary(output_config, model)
          warnings = diagnostics.reject(&:error?)
          unless warnings.empty?
            summary.diagnostics = self.class.dedupe_diagnostics(
              summary.diagnostics + warnings,
            )
          end
          unless model.valid?
            summary.status = "failed"
            return [summary, model, nil]
          end

          return [plan_target(summary, model), model, nil] if mode == :plan

          # site-static build writes stream file by file in write_outputs:
          # validate now without rendering, and keep the serializer for the
          # streaming write pass once every target is valid
          if stream && kind == "site-static"
            serializer = serializer_for(model, kind, resolution)
            checked = serializer.check
            if checked.valid?
              @stream_serializers[output_config.name.to_s] = serializer
            end
            return build_target(summary, model, checked)
          end

          build_target(summary, model, emit_output(model, kind, resolution))
        end

        def target_context(output_config)
          view = @configuration.view(output_config.view)
          layout = @configuration.layout(output_config.layout)
          profile = resolve_profile(output_config)
          resolution = resolve_profile_data(profile)
          diagnostics = reference_diagnostics(
            output_config, view, layout, profile
          )
          diagnostics.concat(resolution.diagnostics) if resolution
          if output_config.destination.to_s.strip.empty?
            diagnostics << diagnostic(
              "missing_destination",
              "Output '#{output_config.name}' has no destination",
              output_config.name.to_s,
              { "output" => output_config.name.to_s },
            )
          end
          [view, layout, profile, resolution, diagnostics]
        end

        def target_summary(output_config, model)
          summary = base_summary(
            output_config,
            status: "planned",
            diagnostics: self.class.dedupe_diagnostics(
              model.diagnostics || [],
            ),
          )
          summary.entry_count = model.view_entries.length
          summary.route_count = model.routes.length
          summary.routes = model.routes.map(&:path)
          summary
        end

        def plan_target(summary, model)
          summary.files = model.routes.map(&:file_path).uniq
          summary.file_count = summary.files.length
          summary
        end

        def build_target(summary, model, emit)
          summary.diagnostics = self.class.dedupe_diagnostics(
            summary.diagnostics + (emit.diagnostics || []),
          )
          if emit.valid?
            summary.files = emit.paths
            summary.file_count = emit.files.length
          else
            summary.status = "failed"
          end
          [summary, model, emit]
        end

        def evaluate_unsupported_kind(output_config, kind, explicit)
          severity = explicit ? "error" : "warning"
          item = diagnostic(
            "unsupported_output_kind",
            "Output '#{output_config.name}' has kind '#{kind}' with no " \
            "site serializer",
            output_config.name.to_s,
            {
              "output" => output_config.name.to_s,
              "kind" => kind,
              "supported" => SUPPORTED_KINDS,
            },
            severity: severity,
          )
          summary = base_summary(
            output_config,
            status: explicit ? "failed" : "skipped",
            diagnostics: [item],
          )
          [summary, nil, nil]
        end

        def resolve_profile(output_config)
          return nil if output_config.profile.to_s.empty?

          @configuration.profile(output_config.profile)
        end

        def resolve_profile_data(profile)
          return nil if profile.nil?

          @profile_resolutions ||= {}
          key = [profile.name.to_s, profile.kind.to_s, profile.source.to_s]
          @profile_resolutions[key] ||= profile_resolver.resolve(profile)
        end

        def profile_resolver
          @profile_resolver ||= ProfileResolver.new(
            configuration: @configuration,
            root: @root,
            config_root: @config_root,
          )
        end

        def profile_validation_diagnostics
          return [] if @configuration.nil?

          @configuration.profiles.flat_map do |profile|
            profile_resolver.resolve(profile).diagnostics
          end
        end

        def reference_diagnostics(output_config, view, layout, profile)
          diagnostics = []
          if view.nil?
            diagnostics << diagnostic(
              "unresolved_view",
              "Output '#{output_config.name}' references unknown view " \
              "'#{output_config.view}'",
              output_config.name.to_s,
              { "view" => output_config.view.to_s },
            )
          end
          if layout.nil?
            diagnostics << diagnostic(
              "unresolved_layout",
              "Output '#{output_config.name}' references unknown layout " \
              "'#{output_config.layout}'",
              output_config.name.to_s,
              { "layout" => output_config.layout.to_s },
            )
          end
          if !output_config.profile.to_s.empty? && profile.nil?
            diagnostics << diagnostic(
              "unresolved_profile",
              "Output '#{output_config.name}' references unknown profile " \
              "'#{output_config.profile}'",
              output_config.name.to_s,
              { "profile" => output_config.profile.to_s },
            )
          end
          diagnostics
        end

        def output_builder_options(output_config)
          raw = output_config.options
          return {} unless raw.is_a?(Hash)

          options = {}
          if raw.key?("skip_aggregate_content")
            options[:skip_aggregate_content] =
              raw["skip_aggregate_content"] == true
          elsif raw.key?(:skip_aggregate_content)
            options[:skip_aggregate_content] =
              raw[:skip_aggregate_content] == true
          end
          options
        end

        def site_model_for(output_config, view, layout, profile, resolution)
          kind = output_config.kind.to_s
          link_routes = if %w[pdf document].include?(kind)
                          link_routes_for_pdf(layout, resolution)
                        else
                          link_routes_for(kind, layout, resolution)
                        end
          graph = effective_graph
          builder_options = output_builder_options(output_config)
          key = [graph.object_id, view.name.to_s, layout.name.to_s,
                 profile&.name.to_s, resolution&.checksum.to_s, link_routes,
                 builder_options, @active_builder_options.object_id]
          options = {
            collection: @configuration.collection,
            edition: @configuration.edition,
            content_fallback: true,
            link_routes: link_routes,
            validate_start_route: %w[site-spa site-static].include?(kind),
            site_profile: resolution&.site_profile,
            theme_profile: resolution&.theme_profile,
            content_theme: resolution&.theme_profile&.source_dir,
            profile_assets: resolution&.assets || [],
          }.merge(@active_builder_options).merge(builder_options)
          @models_cache[key] ||= SiteModel.build(
            graph: graph,
            view: view,
            layout: layout,
            site: @configuration.site,
            profile: profile,
            **options,
          )
        end

        # Routes from sibling outputs of the same serialization kind and
        # layout let a view link to nodes routed by another output in the
        # same site (for example document entries linking to schema pages).
        def link_routes_for(kind, layout, resolution = nil)
          @link_routes_cache ||= {}
          key = [effective_graph.object_id, kind, layout.name.to_s,
                 resolution&.checksum.to_s]
          @link_routes_cache[key] ||= build_link_routes(kind, layout)
        end

        # PDF outputs generally render a subset of the collection's entries
        # (for example only documents) while their entries link to nodes
        # routed by sibling site outputs, so their link routes aggregate
        # every declared output's route index.
        def link_routes_for_pdf(layout, resolution = nil)
          @pdf_link_routes_cache ||= {}
          key = [effective_graph.object_id, layout.name.to_s,
                 resolution&.checksum.to_s]
          @pdf_link_routes_cache[key] ||= begin
            routes = {}
            Array(@configuration.outputs).each do |config|
              view = @configuration.view(config.view)
              next if view.nil?

              output_layout = @configuration.layout(config.layout)
              next if output_layout.nil?

              routes_for_output = route_index_for(
                view, output_layout,
                resolve_profile_data(resolve_profile(config))
              )
              routes_for_output.each do |id, route|
                routes[id] ||= route
              end
            end
            routes
          end
        end

        def build_link_routes(kind, layout)
          routes = {}
          Array(@configuration.outputs).each do |config|
            next unless config.kind.to_s == kind
            next unless config.layout.to_s == layout.name.to_s

            view = @configuration.view(config.view)
            next if view.nil?

            resolution = resolve_profile_data(resolve_profile(config))
            route_index_for(view, layout, resolution).each do |id, route|
              routes[id] ||= route
            end
          end
          routes
        end

        def route_index_for(view, layout, resolution = nil)
          @route_index_cache ||= {}
          key = [effective_graph.object_id, view.name.to_s, layout.name.to_s,
                 resolution&.checksum.to_s]
          @route_index_cache[key] ||= SiteModel::Builder.route_index(
            graph: effective_graph,
            view: view,
            layout: layout,
            site: @configuration.site,
            collection: @configuration.collection,
            edition: @configuration.edition,
            site_profile: resolution&.site_profile,
            theme_profile: resolution&.theme_profile,
          )
        end

        def emit_output(model, kind, resolution = nil)
          serializer_for(model, kind, resolution).emit
        end

        def serializer_for(model, kind, resolution = nil)
          kwargs = serializer_kwargs(kind)
          if kind == "pdf"
            kwargs = pdf_serializer_kwargs(kwargs, resolution)
          elsif kind == "document"
            kwargs = document_serializer_kwargs(kwargs)
          end
          asset_files = content_asset_files(model)
          unless asset_files.empty?
            kwargs[:asset_files] =
              asset_files.merge(kwargs[:asset_files] || {})
          end
          serializer_class_for(kind).new(model, **kwargs)
        end

        def pdf_serializer_kwargs(kwargs, resolution)
          pdf_profile = resolution&.pdf_profile
          merged = kwargs.dup
          merged[:stylesheet] ||= pdf_profile&.path || resolution&.path
          merged[:pdf_profile] ||= pdf_profile
          merged[:presentation_xmls] =
            (@active_builder_options[:presentation_xmls] || {})
              .merge(merged[:presentation_xmls] || {})
          merged[:payload_roots] ||= @active_builder_options[:payload_roots]
          merged[:payloads] ||= @active_builder_options[:payloads]
          merged
        end

        def document_serializer_kwargs(kwargs)
          merged = kwargs.dup
          merged[:presentation_xmls] =
            (@active_builder_options[:presentation_xmls] || {})
              .merge(merged[:presentation_xmls] || {})
          merged[:payload_roots] ||= @active_builder_options[:payload_roots]
          merged[:payloads] ||= @active_builder_options[:payloads]
          merged
        end

        # Reads the content assets the builder registered from the payload
        # roots so both serializers can emit them with the site.
        def content_asset_files(model)
          roots = payload_root_map
          files = {}
          Array(model.assets).each do |asset|
            path = asset.path.to_s
            next unless path.start_with?("assets/content/")

            slug, relative = path.delete_prefix("assets/content/")
              .split("/", 2)
            next if slug.to_s.empty? || relative.to_s.empty?

            root = roots[slug]
            next if root.nil?

            full = File.expand_path(relative, root)
            root_expanded = File.expand_path(root)
            next unless full.start_with?("#{root_expanded}#{File::SEPARATOR}")
            next unless File.file?(full)

            files[path] = File.binread(full)
          end
          files.merge!(model.embedded_files) if model.embedded_files
          files
        end

        def payload_root_map
          @payload_root_map ||= begin
            roots = @active_builder_options[:payload_roots]
            roots = {} unless roots.is_a?(Hash)
            roots.each_with_object({}) do |(key, value), map|
              slug = Graph.slug(key.to_s)
              map[slug] ||= value.to_s unless slug.empty?
            end
          end
        end

        def serializer_class_for(kind)
          case kind
          when "site-spa" then SiteModel::SpaSerializer
          when "site-static" then SiteModel::StaticSerializer
          when "pdf" then SiteModel::PdfSerializer
          when "document" then SiteModel::DocumentSerializer
          end
        end

        def serializer_kwargs(kind)
          allowed = case kind
                    when "site-spa"
                      %i[runtime_schema_version runtime_contract_version
                         frontend_dist asset_files]
                    when "pdf"
                      %i[runtime_schema_version runtime_contract_version
                         asset_files stylesheet pdf_profile presentation_xmls
                         presentation_sources presentation_xml_sources sources
                         source_roots payload_roots payloads renderer]
                    when "document"
                      %i[runtime_schema_version runtime_contract_version
                         asset_files presentation_xmls
                         presentation_sources presentation_xml_sources
                         source_roots payload_roots payloads]
                    else
                      %i[runtime_schema_version runtime_contract_version
                         asset_files slice]
                    end
          @serializer_options.select do |key, _|
            allowed.include?(key.to_sym)
          end
        end

        def write_outputs(targets, emits, destination_root, summaries: [])
          targets.each do |output_config|
            name = output_config.name.to_s
            serializer = (@stream_serializers || {})[name]
            if serializer
              write_stream_output(
                serializer, output_config, emits, summaries,
                destination_root,
              )
              next
            end
            emit = emits[name]
            next if emit.nil? || emit.files.empty?

            SiteModel::FileWriter.write(
              emit.files, destination_for(output_config, destination_root)
            )
          end
          nil
        rescue StandardError => e
          diagnostic(
            "write_error",
            "Cannot write output files: #{e.class}: #{e.message}",
            "outputs",
            {
              "error_class" => e.class.name,
              "message" => e.message,
            },
          )
        end

        # Streaming site-static write: render → write → drop each file;
        # the result carries diagnostics and lightweight file metadata, and
        # the output summary gets the emitted path list/file count.
        def write_stream_output(serializer, output_config, emits, summaries,
                                destination_root)
          result = serializer.write(
            destination_for(output_config, destination_root)
          )
          name = output_config.name.to_s
          emits[name] = result
          summary = summaries.find { |item| item.name.to_s == name }
          if summary && result.valid?
            summary.files = result.paths
            summary.file_count = result.files.length
          end
          return if result.valid?

          diagnostic(
            "write_error",
            "Cannot write output files: #{result.errors.map(&:message).join('; ')}",
            "outputs",
            { "error_class" => "emit", "message" => result.error_codes.join(", ") },
          )
        end

        def destination_for(output_config, destination_root)
          destination = output_config.destination.to_s
          base = destination_root.nil? ? @root : destination_root
          return destination if base.to_s.empty?
          return destination if absolute_path?(destination)

          File.expand_path(destination, base.to_s)
        end

        def absolute_path?(path)
          path.start_with?("/") || path.match?(/\A[A-Za-z]:[\\\/]/)
        end

        def base_summary(output_config, status:, diagnostics: [])
          transform_diagnostics = transform_report_diagnostics
          OutputSummary.new(
            name: output_config.name,
            kind: output_config.kind,
            view: output_config.view,
            layout: output_config.layout,
            profile: output_config.profile,
            destination: output_config.destination,
            status: status,
            routes: [],
            files: [],
            transforms: executed_transform_names,
            transform_diagnostics: transform_diagnostics,
            diagnostics: self.class.dedupe_diagnostics(
              Array(diagnostics) + transform_diagnostics,
            ),
          )
        end

        def diagnostic(code, message, subject, details = {},
                       severity: "error")
          Diagnostic.new(
            code: code,
            severity: severity,
            message: message,
            subject: subject.to_s,
            details: details,
          )
        end
      end

      SitePipeline = Pipeline
    end

    SitePipeline = Collection::Pipeline
  end
end
