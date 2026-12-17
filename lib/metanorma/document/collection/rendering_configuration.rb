# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Static rendering configuration: sources, collection/edition/query,
      # variants and parameters, named views, output layouts, profiles,
      # outputs, site settings and extension references. Serialized through
      # lutaml-model mappings; validate reports typed reference diagnostics.
      class RenderingConfiguration < Lutaml::Model::Serializable
        attribute :schema_version, :string, default: "1"
        attribute :sources, SourceConfig, collection: true,
                                          default: -> { [] }
        attribute :collection, :string
        attribute :edition, :string
        attribute :query, NodeQuery
        attribute :variants, Variant
        attribute :parameters, Parameter, collection: true,
                                          default: -> { [] }
        attribute :transforms, TransformReference, collection: true,
                                                    default: -> { [] }
        attribute :views, View, collection: true, default: -> { [] }
        attribute :layouts, OutputLayout, collection: true,
                                          default: -> { [] }
        attribute :profiles, ProfileReference, collection: true,
                                               default: -> { [] }
        attribute :outputs, OutputConfig, collection: true,
                                          default: -> { [] }
        attribute :site, SiteSettings
        attribute :extensions, ExtensionReference, collection: true,
                                                   default: -> { [] }
        attribute :strict, :boolean, default: false

        yaml do
          map "schema_version", to: :schema_version
          map "sources", to: :sources
          map "collection", to: :collection
          map "edition", to: :edition
          map "query", to: :query
          map "variants", to: :variants
          map "parameters", to: :parameters
          map "transforms", to: :transforms
          map "views", to: :views
          map "layouts", to: :layouts
          map "profiles", to: :profiles
          map "outputs", to: :outputs
          map "site", to: :site
          map "extensions", to: :extensions
          map "strict", to: :strict
        end

        json do
          map "schema_version", to: :schema_version
          map "sources", to: :sources
          map "collection", to: :collection
          map "edition", to: :edition
          map "query", to: :query
          map "variants", to: :variants
          map "parameters", to: :parameters
          map "transforms", to: :transforms
          map "views", to: :views
          map "layouts", to: :layouts
          map "profiles", to: :profiles
          map "outputs", to: :outputs
          map "site", to: :site
          map "extensions", to: :extensions
          map "strict", to: :strict
        end

        def view(name)
          views.find { |item| item.name.to_s == name.to_s }
        end

        def layout(name)
          layouts.find { |item| item.name.to_s == name.to_s }
        end

        def profile(name)
          profiles.find { |item| item.name.to_s == name.to_s }
        end

        def source(name)
          sources.find { |item| item.name.to_s == name.to_s }
        end

        def output(name)
          outputs.find { |item| item.name.to_s == name.to_s }
        end

        def extension(name)
          extensions.find { |item| item.name.to_s == name.to_s }
        end

        def validate(adapters: SourceAdapter.names)
          diagnostics = []
          duplicate_name_diagnostics(diagnostics)
          parameter_diagnostics(diagnostics)
          transform_diagnostics(diagnostics)
          source_diagnostics(diagnostics, adapters)
          query_diagnostics(diagnostics)
          view_diagnostics(diagnostics)
          layout_diagnostics(diagnostics)
          profile_diagnostics(diagnostics)
          extension_diagnostics(diagnostics)
          output_diagnostics(diagnostics)
          site_diagnostics(diagnostics)
          ValidationResult.new(diagnostics: diagnostics)
        end

        private

        def diagnostic(code, message, subject, details = {})
          Diagnostic.new(
            code: code,
            severity: "error",
            message: message,
            subject: subject.to_s,
            details: details,
          )
        end

        def duplicate_name_diagnostics(diagnostics)
          {
            "view" => views,
            "layout" => layouts,
            "profile" => profiles,
            "output" => outputs,
            "source" => sources,
            "extension" => extensions,
            "parameter" => parameters,
          }.each do |section, items|
            names = items.map { |item| item.name.to_s }.reject(&:empty?)
            names.tally.each do |name, count|
              next if count < 2

              diagnostics << diagnostic(
                "duplicate_name",
                "Duplicate #{section} name '#{name}'",
                "#{section}:#{name}",
                { "section" => section, "name" => name, "count" => count },
              )
            end
          end
        end

        def parameter_diagnostics(diagnostics)
          parameters.each_with_index do |parameter, index|
            next unless parameter.name.to_s.empty?

            diagnostics << diagnostic(
              "invalid_parameter",
              "Parameter at index #{index} has no name",
              "parameter[#{index}]",
              { "index" => index },
            )
          end
        end

        def transform_diagnostics(diagnostics)
          transforms.each_with_index do |item, index|
            label = item.name.to_s.empty? ? "transform[#{index}]" : item.name
            if item.file.to_s.empty?
              diagnostics << diagnostic(
                "missing_transform_file",
                "Transform reference '#{label}' has no declaration file",
                label.to_s,
              )
            end
            if item.name.to_s.empty? && !item.file.to_s.empty?
              diagnostics << diagnostic(
                "missing_transform_name",
                "Transform reference at index #{index} has no name",
                label.to_s,
              )
            end
          end
        end

        def source_diagnostics(diagnostics, adapters)
          known = adapters.map(&:to_s)
          sources.each_with_index do |item, index|
            label = item.name.to_s.empty? ? "source[#{index}]" : item.name
            adapter = item.adapter.to_s
            check_source_adapter(diagnostics, label, adapter, known, index)
            next unless item.root.to_s.empty? && item.url.to_s.empty?

            diagnostics << diagnostic(
              "invalid_source",
              "Source '#{label}' needs a root or url",
              label,
              { "index" => index },
            )
          end
        end

        def check_source_adapter(diagnostics, label, adapter, known, index)
          if adapter.empty?
            diagnostics << diagnostic(
              "invalid_source", "Source '#{label}' has no adapter", label,
              { "index" => index }
            )
          elsif !known.include?(adapter)
            diagnostics << diagnostic(
              "unknown_source_adapter",
              "Source '#{label}' uses unknown adapter '#{adapter}'",
              label,
              { "adapter" => adapter, "known" => known },
            )
          end
        end

        def query_diagnostics(diagnostics)
          diagnostics.concat(query.validate_structure.diagnostics) if query
        end

        def view_diagnostics(diagnostics)
          views.each_with_index do |item, index|
            label = item.name.to_s.empty? ? "view[#{index}]" : item.name
            if item.name.to_s.empty?
              diagnostics << diagnostic(
                "invalid_view", "View at index #{index} has no name", label,
                { "index" => index }
              )
            end
            validate_view_query(diagnostics, item, label)
          end
        end

        def validate_view_query(diagnostics, item, label)
          if item.query.nil?
            diagnostics << diagnostic(
              "invalid_view", "View '#{label}' has no query", label
            )
            return
          end
          item.query.validate_structure.diagnostics.each do |finding|
            diagnostics << diagnostic(
              finding.code, finding.message, label,
              finding.details.merge("view" => label)
            )
          end
        end

        def layout_diagnostics(diagnostics)
          layouts.each_with_index do |item, index|
            label = item.name.to_s.empty? ? "layout[#{index}]" : item.name
            if item.name.to_s.empty?
              diagnostics << diagnostic(
                "invalid_layout", "Layout at index #{index} has no name", label,
                { "index" => index }
              )
            end
            item.validate.diagnostics.each do |finding|
              diagnostics << diagnostic(
                finding.code, finding.message, label,
                finding.details.merge("layout" => label)
              )
            end
          end
        end

        def profile_diagnostics(diagnostics)
          profiles.each_with_index do |item, index|
            next unless item.name.to_s.empty?

            diagnostics << diagnostic(
              "invalid_profile",
              "Profile at index #{index} has no name",
              "profile[#{index}]",
              { "index" => index },
            )
          end
        end

        def extension_diagnostics(diagnostics)
          extensions.each_with_index do |item, index|
            next unless item.name.to_s.empty?

            diagnostics << diagnostic(
              "invalid_extension",
              "Extension at index #{index} has no name",
              "extension[#{index}]",
              { "index" => index },
            )
          end
        end

        def output_diagnostics(diagnostics)
          outputs.each_with_index do |item, index|
            label = item.name.to_s.empty? ? "output[#{index}]" : item.name
            if item.kind.to_s.empty?
              diagnostics << diagnostic(
                "invalid_output", "Output '#{label}' has no kind", label,
                { "index" => index }
              )
            end
            check_output_references(diagnostics, item, label)
          end
        end

        def check_output_references(diagnostics, item, label)
          if !item.view.to_s.empty? && view(item.view).nil?
            diagnostics << diagnostic(
              "unresolved_view",
              "Output '#{label}' references unknown view '#{item.view}'",
              label,
              { "view" => item.view.to_s },
            )
          end
          if !item.layout.to_s.empty? && layout(item.layout).nil?
            diagnostics << diagnostic(
              "unresolved_layout",
              "Output '#{label}' references unknown layout '#{item.layout}'",
              label,
              { "layout" => item.layout.to_s },
            )
          end
          if !item.profile.to_s.empty? && profile(item.profile).nil?
            diagnostics << diagnostic(
              "unresolved_profile",
              "Output '#{label}' references unknown profile '#{item.profile}'",
              label,
              { "profile" => item.profile.to_s },
            )
          end
        end

        def site_diagnostics(diagnostics)
          return if site.nil?

          policy = site.routing_policy
          if policy && !RoutingPolicy::HTML_EXTENSION_STYLES.include?(
            policy.html_extension_style.to_s,
          )
            diagnostics << diagnostic(
              "invalid_routing_policy",
              "Unknown html_extension_style '#{policy.html_extension_style}'",
              "site",
              {
                "html_extension_style" => policy.html_extension_style.to_s,
                "allowed" => RoutingPolicy::HTML_EXTENSION_STYLES,
              },
            )
          end
          Array(site.redirects).each_with_index do |redirect, index|
            next unless redirect.from.to_s.empty? || redirect.to.to_s.empty?

            diagnostics << diagnostic(
              "invalid_redirect",
              "Redirect at index #{index} needs from and to",
              "site.redirects[#{index}]",
              { "index" => index },
            )
          end
        end
      end
    end
  end
end
