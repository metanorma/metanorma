# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # Version compatibility between a SiteBundle and the SPA runtime.
      #
      # Versions are "major.minor" (an optional patch segment is ignored
      # for compatibility). A runtime supports any bundle with the same
      # major version and a minor version no newer than its own; a newer
      # major or minor fails with structured diagnostics.
      module Compatibility
        VERSION_PATTERN = /\A(\d+)\.(\d+)(?:\.(\d+))?\z/

        module_function

        def check(bundle, runtime_contract_version: SiteBundle::CONTRACT_VERSION,
                  runtime_schema_version: SiteBundle::SCHEMA_VERSION)
          diagnostics = []
          diagnostics.concat(version_diagnostics(
                               field: "schema_version",
                               actual: bundle.schema_version,
                               runtime: runtime_schema_version,
                               code_prefix: "schema_version",
                             ))
          diagnostics.concat(version_diagnostics(
                               field: "contract_version",
                               actual: bundle.contract_version,
                               runtime: runtime_contract_version,
                               code_prefix: "contract_version",
                             ))
          CompatibilityReport.new(
            compatible: diagnostics.none?(&:error?),
            diagnostics: diagnostics,
          )
        end

        def version_diagnostics(field:, actual:, runtime:, code_prefix:)
          runtime_version = parse(runtime)
          unless runtime_version
            raise ArgumentError, "invalid runtime version #{runtime.inspect}"
          end

          actual_version = parse(actual)
          unless actual_version
            return [diagnostic(
              code: "#{code_prefix}_invalid",
              field: field,
              message: "#{field} #{actual.inspect} is not a supported " \
                       "version string",
              expected: runtime,
              actual: actual,
            )]
          end

          return [] if compatible_versions?(actual_version, runtime_version)

          [diagnostic(
            code: "#{code_prefix}_incompatible",
            field: field,
            message: "#{field} #{actual} is not supported by runtime #{runtime}",
            expected: runtime,
            actual: actual,
          )]
        end

        def parse(version)
          match = VERSION_PATTERN.match(version.to_s)
          return nil unless match

          [match[1].to_i, match[2].to_i, match[3].to_i]
        end

        def compatible_versions?(actual, runtime)
          actual[0] == runtime[0] && actual[1] <= runtime[1]
        end

        def diagnostic(code:, field:, message:, expected:, actual:)
          Diagnostic.new(
            severity: "error",
            code: code,
            field: field,
            message: message,
            expected: expected,
            actual: actual,
          )
        end
      end
    end
  end
end
