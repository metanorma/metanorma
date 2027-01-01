# frozen_string_literal: true

require "lutaml/model"
require_relative "../../diagnostic"
require_relative "../../image"
require_relative "validation_result"

module Metanorma
  module Document
    module Reference
      # A lazy node for a reference to an external file (an SVG image, a
      # YAML/JSON/LML data file, ...). The node holds only metadata: its
      # target, resolved path, media type, lifecycle status, and typed
      # diagnostics. Asset content is read only when a validator asks for
      # it and is not retained on the node or in the cache.
      #
      # Lifecycle: unchecked -> checked (the referenced file exists) ->
      # validated (a format-specific validator ran). A missing file ends in
      # "missing"; a failed validation ends in "invalid" (or stays
      # "checked" when no validator is registered for the media type).
      class Node < Lutaml::Model::Serializable
        STATUSES = %w[unchecked checked missing validated invalid].freeze
        MISSING_RULE = "REF_FILE_MISSING"

        attribute :target, :string
        attribute :kind, :string, default: "file"
        attribute :base_dir, :string
        attribute :resolved_path, :string
        attribute :media_type, :string
        attribute :status, :string, values: STATUSES, default: "unchecked"
        attribute :validator, :string
        attribute :diagnostics, Metanorma::Diagnostic, collection: true

        json do
          map "target", to: :target, render_empty: true
          map "kind", to: :kind, render_empty: true
          map "resolved_path", to: :resolved_path
          map "media_type", to: :media_type
          map "status", to: :status, render_empty: true
          map "validator", to: :validator
          map "diagnostics", to: :diagnostics, render_empty: true
        end

        # A reference node for a Ceradoc::Reference::Edge (for example the
        # image_ref edge a Ceradoc::CoreModel::Image derives from its src):
        # the edge's address is the target and its kind labels the node.
        def self.from_edge(edge, base_dir: nil)
          address = edge.respond_to?(:address) ? edge.address : nil
          target = address ? address.to_s : nil
          kind = edge.respond_to?(:kind) ? edge.kind.to_s : "file"
          new(target: target, kind: kind, base_dir: base_dir)
        end

        def unchecked?
          status == "unchecked"
        end

        def checked?
          %w[checked validated invalid].include?(status)
        end

        def validated?
          %w[validated invalid].include?(status)
        end

        def valid?
          status == "validated"
        end

        def missing?
          status == "missing"
        end

        def external?
          url? || data_uri?
        end

        # Resolution of the reference's existence. URLs and data URIs are
        # external and are marked checked without touching the network or
        # disk; a local path is checked with File.file?.
        def check!(base_dir: self.base_dir)
          self.base_dir = base_dir if base_dir
          return check_external! if external?

          candidate = resolve_candidate(base_dir)
          if candidate && File.file?(candidate)
            self.resolved_path = File.expand_path(candidate)
            self.media_type = media_type_for(resolved_path)
            self.status = "checked"
          else
            self.resolved_path = nil
            self.status = "missing"
            add_diagnostic(missing_diagnostic(candidate))
          end
          self
        end

        # Runs the registered validator for the reference's media type or
        # extension. Returns the ValidationResult; the node keeps status
        # and diagnostics. With include_content: true the result carries
        # the effective (possibly repaired) content and the cache is not
        # read for content; the cached entry never stores content.
        def validate!(registry: Reference.default_registry,
                      cache: Reference.default_cache,
                      repair: true, include_content: false, profile: nil,
                      **options)
          check! if unchecked?
          return failure_result if missing?
          return external_result if external?

          validator = registry.validator_for(
            path: resolved_path, media_type: media_type,
          )
          return no_validator_result(validator) unless validator

          key = cache_key(validator, repair: repair, profile: profile,
                                     options: options)
          cached = cache&.fetch(key)
          if cached && !include_content
            apply_result(cached)
            return cached
          end

          result = validator.validate(
            resolved_path, repair: repair, profile: profile,
                           include_content: include_content, **options
          )
          self.validator = validator.name if validator.respond_to?(:name)
          cache&.write(key, result.without_content)
          apply_result(result)
          result
        end

        private

        def check_external!
          self.status = "checked"
          self.media_type = external_media_type
          self
        end

        def external_media_type
          data_uri? ? media_type_for(target) : nil
        end

        def url?
          ::Metanorma::Image.url?(target)
        end

        def data_uri?
          ::Metanorma::Image.datauri?(target)
        end

        def resolve_candidate(base_dir)
          target.to_s.empty? and return nil

          File.expand_path(target.to_s,
                           base_dir.to_s.empty? ? Dir.pwd : base_dir.to_s)
        end

        def media_type_for(path)
          ::Metanorma::Image.mime_type(path)
        rescue StandardError
          nil
        end

        def add_diagnostic(diagnostic)
          self.diagnostics = Array(diagnostics) + [diagnostic]
        end

        def missing_diagnostic(candidate)
          Metanorma::Diagnostic.new(
            rule_id: MISSING_RULE, stage: "validation",
            source_span: Metanorma::Diagnostic::SourceSpan.new(
              file: candidate || target.to_s,
            ),
            severity: 1, policy: "error", message_ref: MISSING_RULE,
            message: "Referenced file not found: #{target}",
            remediation: "Add the referenced file or correct the path"
          )
        end

        def apply_result(result)
          self.diagnostics = Array(result.diagnostics).dup
          self.status = result.valid? ? "validated" : "invalid"
        end

        def failure_result
          ValidationResult.new(valid: false, diagnostics: Array(diagnostics))
        end

        def external_result
          ValidationResult.new(valid: true, diagnostics: [])
        end

        def no_validator_result(_validator)
          ValidationResult.new(valid: true, diagnostics: [])
        end

        def cache_key(validator, repair:, profile:, options:)
          stat = File.stat(resolved_path)
          [
            resolved_path, stat.size, stat.mtime.to_f,
            validator.respond_to?(:name) ? validator.name : validator.class.name,
            repair ? 1 : 0, profile_key(profile), options_key(options)
          ]
        end

        def profile_key(profile)
          return nil if profile.nil?

          name = profile.respond_to?(:name) ? profile.name : nil
          [profile.class.name, name || profile.to_s]
        end

        def options_key(options)
          options.sort_by { |key, _| key.to_s }.map do |key, value|
            [key.to_s, value.respond_to?(:name) ? value.name : value.to_s]
          end
        end
      end
    end
  end
end
