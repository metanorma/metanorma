# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Source adapter that materializes a serialized collection graph
      # document. The graph path is declared with the `graph` (or
      # `graph_file`) option, or discovered from conventional locations
      # relative to the source root.
      class GraphDocumentAdapter < SourceAdapter
        adapter_name "collection-graph"

        DEFAULT_PATHS = %w[
          collection-graph.yaml
          collection-graph.yml
          collection-graph.json
        ].freeze

        def materialize
          path = graph_path
          if path.nil?
            return missing_graph_result
          end

          result = GraphLoader.load_file(
            path,
            adapter: adapter_name,
            root: root.to_s,
          )
          SourceResult.new(
            adapter: adapter_name,
            root: root.to_s,
            graph: result.graph,
            diagnostics: result.diagnostics,
          )
        end

        protected

        def candidate_paths
          DEFAULT_PATHS.map { |name| File.join(root.to_s, name) }
        end

        private

        def graph_path
          configured = configured_graph_option
          return resolve_path(configured) unless configured.to_s.empty?

          candidate_paths.find { |path| File.file?(path) }
        end

        def configured_graph_option
          options["graph"] || options[:graph] ||
            options["graph_file"] || options[:graph_file]
        end

        def resolve_path(value)
          File.expand_path(value.to_s, root.to_s)
        end

        def missing_graph_result
          diagnostic = Diagnostic.new(
            code: "missing_graph_document",
            severity: "error",
            message: "Source '#{adapter_name}' has no serialized collection " \
                     "graph document",
            subject: root.to_s,
            details: {
              "adapter" => adapter_name.to_s,
              "root" => root.to_s,
              "searched" => candidate_paths,
            },
          )
          SourceResult.new(
            adapter: adapter_name,
            root: root.to_s,
            graph: nil,
            diagnostics: [diagnostic],
          )
        end
      end

      # Directory-tree source adapter used by collection configurations that
      # point at a document tree. In the model-driven pipeline, a directory
      # tree is materialized from its serialized graph model when present
      # (model/collection-graph.*); a tree without one reports a clear
      # diagnostic instead of silently returning an empty graph.
      class DirectoryTreeAdapter < GraphDocumentAdapter
        adapter_name "directory-tree"

        protected

        def candidate_paths
          %w[
            model/collection-graph.yaml
            model/collection-graph.yml
            model/collection-graph.json
          ].map { |name| File.join(root.to_s, name) } +
            super
        end
      end

      # Legacy collection manifest source adapter. Supports collections
      # whose graph has been materialized to a serialized graph document
      # under the source root; otherwise reports what was searched.
      class CollectionManifestAdapter < GraphDocumentAdapter
        adapter_name "metanorma-collection-manifest"

        protected

        def candidate_paths
          %w[
            model/collection-graph.yaml
            model/collection-graph.yml
            model/collection-graph.json
          ].map { |name| File.join(root.to_s, name) } +
            super
        end
      end
    end
  end
end
