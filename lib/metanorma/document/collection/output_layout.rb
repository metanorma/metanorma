# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # One output envelope: a single path (route or file) with the view
      # entries assigned to it.
      class Envelope < Lutaml::Model::Serializable
        attribute :path, :string
        attribute :key, :string
        attribute :entries, Entry, collection: true, default: -> { [] }

        yaml do
          map "path", to: :path
          map "key", to: :key
          map "entries", to: :entries
        end

        json do
          map "path", to: :path
          map "key", to: :key
          map "entries", to: :entries
        end

        def node_ids
          entries.map { |entry| entry.node&.id }
        end
      end

      # Layout output: computed envelopes plus deterministic diagnostics.
      class LayoutResult < Lutaml::Model::Serializable
        attribute :envelopes, Envelope, collection: true, default: -> { [] }
        attribute :diagnostics, Diagnostic, collection: true,
                                            default: -> { [] }

        yaml do
          map "envelopes", to: :envelopes
          map "diagnostics", to: :diagnostics
        end

        json do
          map "envelopes", to: :envelopes
          map "diagnostics", to: :diagnostics
        end

        def valid?
          diagnostics.none?(&:error?)
        end

        def errors
          diagnostics.select(&:error?)
        end

        def error_codes
          errors.map(&:code)
        end

        def paths
          envelopes.map(&:path)
        end
      end

      # Serializer-oriented mapping from view entries to output envelopes.
      # Strategies: one-entry-per-route, one-entry-per-file, grouped (with
      # group_by), single-publication. Paths are deterministic expansions of
      # a path template; collisions and orphan entries are diagnostics.
      class OutputLayout < Lutaml::Model::Serializable
        include HashDefaults

        STRATEGIES = %w[one-entry-per-route one-entry-per-file grouped
                        single-publication].freeze
        PER_ENTRY_STRATEGIES = %w[one-entry-per-route
                                  one-entry-per-file].freeze
        TOKENS = %w[id kind slug title_slug anchor root root_id
                    ancestor_path level numbering index group
                    group_slug].freeze
        TOKEN_PATTERN = /\{([a-z_]+)\}/

        attribute :name, :string
        attribute :strategy, :string, default: "one-entry-per-route"
        attribute :path_template, :string, default: "{id}.html"
        attribute :group_by, :string
        hash_attribute :metadata

        yaml do
          map "name", to: :name
          map "strategy", to: :strategy
          map "path_template", to: :path_template
          map "group_by", to: :group_by
          map "metadata", to: :metadata
        end

        json do
          map "name", to: :name
          map "strategy", to: :strategy
          map "path_template", to: :path_template
          map "group_by", to: :group_by
          map "metadata", to: :metadata
        end

        def validate
          diagnostics = []
          unless STRATEGIES.include?(strategy.to_s)
            diagnostics << error_diagnostic(
              "unknown_layout_strategy",
              "Layout '#{name}' has unknown strategy '#{strategy}'",
              name.to_s,
              { "strategy" => strategy.to_s, "allowed" => STRATEGIES },
            )
          end
          if strategy.to_s == "grouped" && group_by.to_s.empty?
            diagnostics << error_diagnostic(
              "missing_group_by",
              "Grouped layout '#{name}' needs a group_by field",
              name.to_s,
            )
          end
          unknown_tokens_in(path_template.to_s).each do |token|
            diagnostics << error_diagnostic(
              "unknown_path_token",
              "Layout '#{name}' uses unknown path token '{#{token}}'",
              name.to_s,
              { "token" => token, "allowed" => TOKENS },
            )
          end
          ValidationResult.new(diagnostics: diagnostics)
        end

        def envelopes(entries)
          entries = Array(entries)
          diagnostics = validate.diagnostics.dup
          if entries.empty?
            diagnostics << error_diagnostic(
              "empty_view",
              "Layout '#{name}' received no view entries",
              name.to_s,
            )
            return LayoutResult.new(envelopes: [], diagnostics: diagnostics)
          end
          built = case strategy.to_s
                  when *PER_ENTRY_STRATEGIES
                    build_per_entry(entries, diagnostics)
                  when "grouped"
                    build_grouped(entries, diagnostics)
                  when "single-publication"
                    build_single(entries, diagnostics)
                  else
                    []
                  end
          LayoutResult.new(envelopes: built, diagnostics: diagnostics)
        end

        alias apply envelopes

        private

        def error_diagnostic(code, message, subject, details = {})
          Diagnostic.new(code: code, severity: "error", message: message,
                         subject: subject, details: details)
        end

        def orphan_diagnostic(entry, reason)
          entry_id = entry&.node&.id.to_s
          error_diagnostic(
            "orphan_entry",
            "Entry '#{entry_id}' could not be placed by layout '#{name}'",
            entry_id,
            { "entry_id" => entry_id, "reason" => reason },
          )
        end

        def node_ids(entries)
          entries.filter_map { |entry| entry.node&.id }
        end

        def build_per_entry(entries, diagnostics)
          seen = {}
          entries.each_with_index.filter_map do |entry, index|
            path = expanded_path(entry, index: index)
            finish_envelope(path, [entry], seen, diagnostics)
          end
        end

        def build_grouped(entries, diagnostics)
          return [] if group_by.to_s.empty?

          groups = {}
          order = []
          entries.each do |entry|
            key = group_key(entry)
            if key.nil?
              diagnostics << orphan_diagnostic(entry, "missing_group_key")
              next
            end
            unless groups.key?(key)
              groups[key] = []
              order << key
            end
            groups[key] << entry
          end
          seen = {}
          order.each_with_index.filter_map do |key, group_index|
            group_entries = groups[key]
            path = expanded_path(group_entries.first, index: group_index,
                                                      group: key)
            finish_envelope(path, group_entries, seen, diagnostics, key: key)
          end
        end

        def build_single(entries, diagnostics)
          seen = {}
          path = expanded_path(entries.first, index: 0)
          envelope = finish_envelope(path, entries, seen, diagnostics)
          envelope ? [envelope] : []
        end

        def finish_envelope(path, entries, seen, diagnostics, key: nil)
          if path.nil?
            diagnostics << orphan_diagnostic(entries.first, "missing_path")
            return nil
          end
          problem = path_problem(path)
          if problem
            diagnostics << error_diagnostic(
              "invalid_path",
              "Invalid layout path '#{path}': #{problem}",
              path,
              {
                "path" => path,
                "reason" => problem,
                "entry_ids" => node_ids(entries),
              },
            )
            return nil
          end
          if seen.key?(path)
            diagnostics << error_diagnostic(
              "path_collision",
              "Layout path collision at '#{path}'",
              path,
              {
                "path" => path,
                "entry_ids" => [seen[path], *node_ids(entries)].compact,
              },
            )
            return nil
          end
          seen[path] = node_ids(entries).first
          Envelope.new(path: path, key: key, entries: entries)
        end

        def expanded_path(entry, index:, group: nil)
          template = path_template.to_s
          template = "{id}.html" if template.empty?
          return nil if unknown_tokens_in(template).any?

          values = token_values(entry, index: index, group: group)
          path = template.gsub(TOKEN_PATTERN) do
            values.fetch(Regexp.last_match(1), "").to_s
          end
          # A leading token such as {ancestor_path} can be empty for a root
          # entry; collapse the resulting empty segments without turning a
          # deliberately absolute template into a relative path.
          path = path.gsub(%r{/+}, "/")
          path = path.sub(%r{\A/+}, "") unless template.start_with?("/")
          path
        end

        def token_values(entry, index:, group: nil)
          node = entry.node
          ancestors = entry.ancestors || []
          ids = ancestors.filter_map(&:id)
          root = ids.first || node&.id
          values = {
            "id" => node&.id,
            "kind" => node&.kind,
            "slug" => Graph.slug(node&.id.to_s),
            "title_slug" => Graph.slug(entry.title.to_s),
            "anchor" => entry.anchor,
            "root" => root,
            "root_id" => root,
            "ancestor_path" => ids.join("/"),
            "level" => entry.level,
            "numbering" => entry.numbering,
            "index" => index,
            "group" => group,
            "group_slug" => Graph.slug(group.to_s),
          }
          values.transform_values { |value| value.nil? ? "" : value }
        end

        def unknown_tokens_in(template)
          template.scan(TOKEN_PATTERN).flatten.uniq.reject do |token|
            TOKENS.include?(token)
          end
        end

        def group_key(entry)
          field = group_by.to_s
          return nil if field.empty?

          value = case field
                  when "parent" then entry.ancestors.last&.id
                  when "root" then entry.ancestors.first&.id || entry.node&.id
                  when "kind" then entry.node&.kind
                  else group_key_from_field(entry, field)
                  end
          value = value.to_s
          value.empty? ? nil : value
        end

        def group_key_from_field(entry, field)
          if field.start_with?("metadata.")
            entry.node&.metadata_value(field.delete_prefix("metadata."))
          else
            NodeQuery.field_value(entry.node, field)
          end
        end

        def path_problem(path)
          return "empty path" if path.to_s.strip.empty?
          if path.start_with?("/") || path.match?(/\A[A-Za-z]:[\\\/]/)
            return "absolute path"
          end
          return "backslash not allowed" if path.include?("\\")
          return "null byte not allowed" if path.include?("\x00")

          segments = path.split("/")
          return "empty path segment" if segments.any?(&:empty?)
          if segments.include?("..") || segments.include?(".")
            return "relative segment not allowed"
          end

          nil
        end
      end
    end
  end
end
