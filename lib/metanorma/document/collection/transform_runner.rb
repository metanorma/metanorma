# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Resolves transform references from a rendering configuration, loads
      # and validates their declarations, and executes them in declared order
      # over the collection graph before view selection and output planning.
      # The input graph is never mutated: each executed transform returns a
      # new graph that becomes the input of the next declaration.
      class TransformRunner
        Result = Struct.new(:graph, :diagnostics, :transforms,
                            keyword_init: true)

        attr_reader :references, :graph, :bases, :registry

        def initialize(references:, graph:, bases: [], registry: nil)
          @references = Array(references)
          @graph = graph
          @bases = Array(bases).compact.map(&:to_s).reject(&:empty?).uniq
          @registry = registry || TransformRegistry.default
        end

        def call
          diagnostics = []
          executed = []
          working = graph

          references.each_with_index do |reference, index|
            outcome = apply_reference(reference, index, working)
            diagnostics.concat(outcome[:diagnostics])
            executed.concat(outcome[:transforms])
            working = outcome[:graph]
            break if outcome[:diagnostics].any?(&:error?)
          end

          Result.new(
            graph: working,
            diagnostics: dedupe(diagnostics),
            transforms: executed,
          )
        end

        class << self
          # Resolves a declared transform path against the supplied bases
          # (configuration directory first, then pipeline/package roots).
          # Absolute paths are used verbatim. When no candidate exists the
          # first base is used so diagnostics report where the file was
          # expected.
          def resolve_path(file, bases)
            path = file.to_s
            return File.expand_path(path) if absolute_path?(path)

            resolved_bases = Array(bases).compact.map(&:to_s)
              .reject(&:empty?).uniq
            resolved_bases.each do |base|
              candidate = File.expand_path(path, base)
              return candidate if File.file?(candidate)
            end
            return File.expand_path(path) if resolved_bases.empty?

            File.expand_path(path, resolved_bases.first)
          end

          def absolute_path?(path)
            path.start_with?("/") || path.match?(/\A[A-Za-z]:[\\\/]/)
          end
        end

        private

        def apply_reference(reference, index, working)
          label = reference_label(reference, index)
          diagnostics = []
          diagnostics.concat(reference_diagnostics(reference, label, index))
          return failure(working, diagnostics) if diagnostics.any?(&:error?)

          path = self.class.resolve_path(reference.file, bases)
          loaded = TransformLoader.load_file(path)
          diagnostics.concat(loaded.diagnostics)
          return failure(working, diagnostics) if loaded.definition.nil? ||
            loaded.diagnostics.any?(&:error?)

          definition = loaded.definition
          diagnostics.concat(
            mismatch_diagnostics(reference, definition, path, label),
          )
          return failure(working, diagnostics) if diagnostics.any?(&:error?)

          execution = TransformExecutor.new(
            graph: working,
            definition: definition,
            parameters: reference.parameters || {},
            registry: registry,
          ).call
          diagnostics.concat(execution.diagnostics)
          return failure(working, diagnostics) if execution.errors.any?

          {
            graph: execution.graph || working,
            diagnostics: diagnostics,
            transforms: [definition.id.to_s],
          }
        rescue StandardError => e
          diagnostics ||= []
          diagnostics << diagnostic(
            "transform_execution_error",
            "Transform '#{label}' failed: #{e.class}: #{e.message}",
            label,
            { "transform" => label.to_s, "error_class" => e.class.name,
              "message" => e.message },
          )
          failure(working, diagnostics)
        end

        def reference_label(reference, index)
          name = reference.name.to_s
          name.empty? ? "transform[#{index}]" : name
        end

        def reference_diagnostics(reference, label, index)
          diagnostics = []
          if reference.file.to_s.empty?
            diagnostics << diagnostic(
              "missing_transform_file",
              "Transform reference '#{label}' has no declaration file",
              label,
              { "transform" => label, "index" => index },
            )
          end
          if reference.name.to_s.empty?
            diagnostics << diagnostic(
              "missing_transform_name",
              "Transform reference at index #{index} has no name",
              label,
              { "transform" => label, "index" => index },
            )
          end
          diagnostics
        end

        def mismatch_diagnostics(reference, definition, path, label)
          diagnostics = []
          if definition.id.to_s != reference.name.to_s
            diagnostics << diagnostic(
              "transform_id_mismatch",
              "Transform declaration '#{definition.id}' at '#{path}' does " \
              "not match reference name '#{reference.name}'",
              label,
              {
                "transform" => reference.name.to_s,
                "expected" => reference.name.to_s,
                "actual" => definition.id.to_s,
                "file" => path.to_s,
              },
            )
          end
          expected_version = reference.version.to_s
          actual_version = definition.version.to_s
          return diagnostics if expected_version.empty? ||
            expected_version == actual_version

          diagnostics << diagnostic(
            "transform_version_mismatch",
            "Transform '#{definition.id}' at '#{path}' has version " \
            "'#{actual_version}', expected '#{expected_version}'",
            label,
            {
              "transform" => reference.name.to_s,
              "expected" => expected_version,
              "actual" => actual_version,
              "file" => path.to_s,
            },
          )
          diagnostics
        end

        def failure(working, diagnostics)
          { graph: working, diagnostics: diagnostics, transforms: [] }
        end

        def diagnostic(code, message, subject, details = {})
          Diagnostic.new(
            code: code,
            severity: "error",
            message: message,
            subject: subject.to_s,
            details: details,
          )
        end

        def dedupe(diagnostics)
          seen = {}
          diagnostics.each_with_object([]) do |item, result|
            key = [item.code.to_s, item.subject.to_s, item.message.to_s]
            next if seen[key]

            seen[key] = true
            result << item
          end
        end
      end
    end
  end
end
