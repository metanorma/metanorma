# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # A declarative, named selection over a graph. A view yields addressable
      # entries with derived context; it never splits or duplicates content.
      class View < Lutaml::Model::Serializable
        attribute :name, :string
        attribute :description, :string
        attribute :query, NodeQuery

        yaml do
          map "name", to: :name
          map "description", to: :description
          map "query", to: :query
        end

        json do
          map "name", to: :name
          map "description", to: :description
          map "query", to: :query
        end

        def query_or_default
          query || NodeQuery.new
        end

        def entries(graph, scope: nil)
          query_or_default.select(graph, scope: scope)
        end

        alias select entries

        def validate(graph, scope: nil)
          target = scope || graph
          diagnostics = query_or_default.validate(target).diagnostics.dup
          if entries(graph, scope: scope).empty?
            diagnostics << Diagnostic.new(
              code: "empty_view",
              severity: "error",
              message: "View '#{name}' selects no nodes",
              subject: name.to_s,
            )
          end
          ValidationResult.new(diagnostics: diagnostics)
        end

        def validate_structure
          diagnostics = query_or_default.validate_structure.diagnostics.dup
          if name.to_s.empty?
            diagnostics << Diagnostic.new(
              code: "invalid_view",
              severity: "error",
              message: "View has no name",
              subject: "",
            )
          end
          if query.nil?
            diagnostics << Diagnostic.new(
              code: "invalid_view",
              severity: "error",
              message: "View '#{name}' has no query",
              subject: name.to_s,
            )
          end
          ValidationResult.new(diagnostics: diagnostics)
        end
      end
    end
  end
end
