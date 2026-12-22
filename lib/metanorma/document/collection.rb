# frozen_string_literal: true

require "lutaml/model"

module Metanorma
  module Document
    # Model-driven collection layer: a typed graph of information nodes and
    # relations, declarative graph views, output layouts, static rendering
    # configuration, and source adapters. Every model is declared with
    # lutaml-model so serialization is generated, never hand-written.
    module Collection
      autoload :Identity, "metanorma/document/collection/identity"
      autoload :HashDefaults, "metanorma/document/collection/hash_defaults"
      autoload :Variant, "metanorma/document/collection/variant"
      autoload :SourceBinding, "metanorma/document/collection/source_binding"
      autoload :PayloadReference,
               "metanorma/document/collection/payload_reference"
      autoload :InformationNode,
               "metanorma/document/collection/information_node"
      autoload :Node, "metanorma/document/collection/node"
      autoload :Relation, "metanorma/document/collection/relation"
      autoload :Diagnostic, "metanorma/document/collection/diagnostic"
      autoload :ValidationResult,
               "metanorma/document/collection/validation_result"
      autoload :Graph, "metanorma/document/collection/graph"
      autoload :GraphScope, "metanorma/document/collection/graph_scope"
      autoload :MergeResult, "metanorma/document/collection/merge_result"
      autoload :Entry, "metanorma/document/collection/entry"
      autoload :ContextNode, "metanorma/document/collection/entry"
      autoload :OutgoingLink, "metanorma/document/collection/entry"
      autoload :NodeQuery, "metanorma/document/collection/node_query"
      autoload :Predicate, "metanorma/document/collection/node_query"
      autoload :View, "metanorma/document/collection/view"
      autoload :OutputLayout, "metanorma/document/collection/output_layout"
      autoload :Envelope, "metanorma/document/collection/output_layout"
      autoload :LayoutResult, "metanorma/document/collection/output_layout"
      autoload :SourceAdapter, "metanorma/document/collection/source_adapter"
      autoload :SourceResult, "metanorma/document/collection/source_adapter"
      autoload :ManifestAdapter,
               "metanorma/document/collection/manifest_adapter"
      autoload :SourceManifest,
               "metanorma/document/collection/manifest_adapter"
      autoload :ManifestEntry,
               "metanorma/document/collection/manifest_adapter"
      autoload :MetanormaManifestSource,
               "metanorma/document/collection/metanorma_manifest"
      autoload :MetanormaManifestCollection,
               "metanorma/document/collection/metanorma_manifest"
      autoload :MetanormaSiteManifest,
               "metanorma/document/collection/metanorma_manifest"
      autoload :MetanormaManifestDocument,
               "metanorma/document/collection/metanorma_manifest"
      autoload :MetanormaManifestBuilder,
               "metanorma/document/collection/metanorma_manifest"
      autoload :LegacyCollectionManifest,
               "metanorma/document/collection/legacy_collection_manifest"
      autoload :SourceCompiler,
               "metanorma/document/collection/source_compiler"
      autoload :RenderingConfiguration,
               "metanorma/document/collection/rendering_configuration"
      autoload :SourceConfig, "metanorma/document/collection/source_config"
      autoload :Parameter, "metanorma/document/collection/parameter"
      autoload :OutputConfig, "metanorma/document/collection/output_config"
      autoload :SiteSettings, "metanorma/document/collection/site_settings"
      autoload :RoutingPolicy, "metanorma/document/collection/site_settings"
      autoload :Redirect, "metanorma/document/collection/site_settings"
      autoload :ExtensionReference,
               "metanorma/document/collection/extension_reference"
      autoload :ProfileReference,
               "metanorma/document/collection/profile_reference"
      autoload :ProfileValueCheck,
               "metanorma/document/collection/profile_value_check"
      autoload :SiteProfile, "metanorma/document/collection/site_profile"
      autoload :ThemeProfile, "metanorma/document/collection/theme_profile"
      autoload :PdfProfile, "metanorma/document/collection/pdf_profile"
      autoload :ProfileAsset, "metanorma/document/collection/profile_asset"
      autoload :ProfileLoader, "metanorma/document/collection/profile_loader"
      autoload :ProfileResolver,
               "metanorma/document/collection/profile_resolver"
      autoload :ConfigurationLoader,
               "metanorma/document/collection/configuration_loader"
      autoload :GraphLoader, "metanorma/document/collection/graph_loader"
      autoload :GraphDocumentAdapter,
               "metanorma/document/collection/graph_document_adapter"
      autoload :DirectoryTreeAdapter,
               "metanorma/document/collection/graph_document_adapter"
      autoload :CollectionManifestAdapter,
               "metanorma/document/collection/graph_document_adapter"
      autoload :TransformParameter,
               "metanorma/document/collection/transform_definition"
      autoload :TransformExpression,
               "metanorma/document/collection/transform_expression"
      autoload :TransformAssignment,
               "metanorma/document/collection/transform_expression"
      autoload :TransformTemplate,
               "metanorma/document/collection/transform_expression"
      autoload :TransformReference,
               "metanorma/document/collection/transform_reference"
      autoload :TransformStep,
               "metanorma/document/collection/transform_definition"
      autoload :TransformDefinition,
               "metanorma/document/collection/transform_definition"
      autoload :TransformLoader,
               "metanorma/document/collection/transform_loader"
      autoload :TransformOperator,
               "metanorma/document/collection/transform_operator"
      autoload :TransformOperatorResult,
               "metanorma/document/collection/transform_operator"
      autoload :TransformRegistry,
               "metanorma/document/collection/transform_operator"
      autoload :TransformExecutionResult,
               "metanorma/document/collection/transform_executor"
      autoload :TransformExecutor,
               "metanorma/document/collection/transform_executor"
      autoload :TransformRunner,
               "metanorma/document/collection/transform_runner"
      autoload :Pipeline, "metanorma/document/collection/pipeline"
      autoload :SitePipeline, "metanorma/document/collection/pipeline"
    end
  end
end
