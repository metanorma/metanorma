# frozen_string_literal: true

require "yaml"

module Metanorma
  module Document
    module Collection
      # Entry in a source manifest describing one document-level node.
      class ManifestEntry < Lutaml::Model::Serializable
        include HashDefaults

        attribute :identifier, :string
        attribute :canonical, :string
        attribute :path, :string
        attribute :title, :string
        attribute :kind, :string, default: "document"
        attribute :order, :integer
        attribute :parent, :string
        attribute :aliases, :string, collection: true, default: -> { [] }
        attribute :content_hash, :string
        attribute :variant, Variant
        hash_attribute :metadata

        yaml do
          map "identifier", to: :identifier
          map "canonical", to: :canonical
          map "path", to: :path
          map "title", to: :title
          map "kind", to: :kind
          map "order", to: :order
          map "parent", to: :parent
          map "aliases", to: :aliases
          map "content_hash", to: :content_hash
          map "variant", to: :variant
          map "metadata", to: :metadata
        end

        json do
          map "identifier", to: :identifier
          map "canonical", to: :canonical
          map "path", to: :path
          map "title", to: :title
          map "kind", to: :kind
          map "order", to: :order
          map "parent", to: :parent
          map "aliases", to: :aliases
          map "content_hash", to: :content_hash
          map "variant", to: :variant
          map "metadata", to: :metadata
        end
      end

      # Declarative manifest of a collection source: optional publication
      # collection node plus document entries and containment order.
      class SourceManifest < Lutaml::Model::Serializable
        attribute :schema_version, :string, default: "1"
        attribute :collection, :string
        attribute :title, :string
        attribute :edition, :string
        attribute :documents, ManifestEntry, collection: true,
                                             default: -> { [] }

        yaml do
          map "schema_version", to: :schema_version
          map "collection", to: :collection
          map "title", to: :title
          map "edition", to: :edition
          map "documents", to: :documents
        end

        json do
          map "schema_version", to: :schema_version
          map "collection", to: :collection
          map "title", to: :title
          map "edition", to: :edition
          map "documents", to: :documents
        end
      end

      # Minimal manifest adapter: reads a directory's manifest.yml into a
      # Graph with provenance and ordered containment relations.
      class ManifestAdapter < SourceAdapter
        adapter_name "manifest"

        def materialize
          manifest_path = File.join(root.to_s, manifest_file)
          if metanorma_manifest?(manifest_path)
            return MetanormaManifestBuilder.new(
              root: root, options: options, manifest_path: manifest_path,
              adapter_name: adapter_name
            ).build
          end

          manifest = SourceManifest.from_yaml(File.read(manifest_path))
          graph = build_graph(manifest)
          SourceResult.new(
            adapter: adapter_name,
            root: root.to_s,
            graph: graph,
            diagnostics: graph.validate.diagnostics,
          )
        rescue SystemCallError, Lutaml::Model::Error, Psych::Exception => e
          SourceResult.new(
            adapter: adapter_name,
            root: root.to_s,
            graph: Graph.new,
            diagnostics: [adapter_error(manifest_path, e)],
          )
        end

        private

        # A Metanorma site manifest (`metanorma.yml`) carries its source
        # list under the top-level `metanorma` key; the collection manifest
        # shape has documents at the top level.
        def metanorma_manifest?(manifest_path)
          data = YAML.safe_load_file(manifest_path, aliases: true)
          data.is_a?(Hash) && data.key?("metanorma")
        end

        def manifest_file
          options["manifest"] || options[:manifest] || "manifest.yml"
        end

        def adapter_error(manifest_path, error)
          Diagnostic.new(
            code: "adapter_error",
            severity: "error",
            message: "Cannot load manifest '#{manifest_path}': #{error.message}",
            subject: manifest_path.to_s,
            details: {
              "adapter" => adapter_name.to_s,
              "root" => root.to_s,
            },
          )
        end

        def build_graph(manifest)
          nodes = []
          relations = []
          root_id = manifest.collection.to_s
          root_id = nil if root_id.empty?
          nodes << publication_node(manifest, root_id) if root_id
          Array(manifest.documents).each_with_index do |entry, index|
            nodes << node_for(entry, manifest)
            append_relation(relations, entry, root_id, index)
          end
          Graph.new(nodes: nodes, relations: relations)
        end

        def publication_node(manifest, root_id)
          title = manifest.title.to_s
          InformationNode.new(
            id: root_id,
            kind: "publication",
            title: title.empty? ? root_id : title,
            identity: Identity.new(canonical: root_id),
            variant: Variant.new(edition: manifest.edition),
          )
        end

        def node_for(entry, manifest)
          identifier = entry.identifier.to_s
          canonical = entry.canonical.to_s
          canonical = identifier if canonical.empty?
          InformationNode.new(
            id: identifier,
            kind: entry.kind.to_s.empty? ? "document" : entry.kind,
            title: entry.title,
            identity: Identity.new(
              canonical: canonical,
              aliases: entry.aliases || [],
              content_hash: entry.content_hash,
            ),
            variant: entry.variant || Variant.new(edition: manifest.edition),
            source_bindings: [source_binding(entry)],
            payload: payload_for(entry),
            metadata: entry.metadata || {},
          )
        end

        def source_binding(entry)
          SourceBinding.new(
            adapter: adapter_name,
            root: root.to_s,
            path: entry.path,
          )
        end

        def payload_for(entry)
          path = entry.path.to_s
          return nil if path.empty?

          PayloadReference.new(family: "metanorma-document", ref: path)
        end

        def append_relation(relations, entry, root_id, index)
          target = entry.parent.to_s.empty? ? root_id : entry.parent.to_s
          return if target.nil? || target.empty?

          relations << Relation.new(
            type: "contains",
            from: target,
            to: entry.identifier.to_s,
            order: entry.order || (index + 1),
            role: "member",
          )
        end
      end
    end
  end
end
