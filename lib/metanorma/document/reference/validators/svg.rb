# frozen_string_literal: true

require_relative "../../../diagnostic"
require_relative "../../../image"
require_relative "../validation_result"

module Metanorma
  module Document
    module Reference
      module Validators
        # SVG external-reference validator: Claricle's well-formedness gate
        # and deterministic repair (illegal XML 1.0 characters, missing
        # namespace, misplaced declaration, base profile remediations)
        # followed, when a conformance profile is supplied, by the
        # Eikogram conformance profile and its remediations. Every
        # diagnostic carries the asset path and the issue position.
        class Svg
          NAME = "svg"
          MEDIA_TYPES = ["image/svg+xml"].freeze
          EXTENSIONS = ["svg"].freeze

          REPAIR_TEMPLATE = "Repaired SVG image %s: %s"
          INVALID_TEMPLATE = "Invalid SVG image %s: %s"
          WARNING_TEMPLATE = "SVG image warning %s: %s"
          PROFILE_TEMPLATES = {
            "STANDOC_55" => "Corrupt SVG image detected, error found: %s %s%s%s",
            "STANDOC_56" => "Corrupt SVG image detected, could not be fixed: %s %s%s%s",
            "STANDOC_57" => "SVG image warning: %s %s%s%s",
            "STANDOC_58" => "Corrupt SVG image detected, fix attempted: %s %s: %s %s, Node: %s",
            "STANDOC_59" => "SVG unresolved internal reference: %s line %s",
          }.freeze

          attr_reader :name, :media_types, :extensions

          def initialize
            @name = NAME
            @media_types = MEDIA_TYPES
            @extensions = EXTENSIONS
          end

          # Validates the SVG file at +path+. Claricle's well-formedness
          # gate and deterministic repair always run; +profile+ (an
          # Eikogram conform profile object) adds the document's
          # conformance profile validation and remediation.
          def validate(path, repair: true, profile: nil,
                       include_content: false, doc_ids: nil, doc_anchors: nil,
                       **_options)
            path = File.expand_path(path.to_s)
            report = ::Metanorma::Image.svg_conformance_report(path)
            raw = report.valid == :yes ? nil : File.binread(path)
            state = base_check(path, report, raw, repair, profile.nil?)
            diagnostics = state[:diagnostics]
            well_formed = state[:well_formed]
            content = state[:content]
            valid = state[:valid]

            if well_formed && profile
              content ||= File.read(path, encoding: "utf-8")
              profile_valid, profile_content, profile_diags =
                profile_validate(content, profile, path, repair,
                                 doc_ids, doc_anchors)
              diagnostics += profile_diags
              content = profile_content if profile_content
              valid = profile_valid
            end

            if include_content && well_formed && content.nil?
              content = File.read(path, encoding: "utf-8")
            end

            ValidationResult.new(
              valid: well_formed && valid, diagnostics: diagnostics,
              content: include_content ? utf8_text(content) : nil
            )
          rescue StandardError => e
            diagnostic = build_diagnostic(
              code: "STANDOC_78", path: path,
              message: format(INVALID_TEMPLATE, path, "#{e.class}: #{e.message}"),
              severity: 1, policy: "error"
            )
            ValidationResult.new(valid: false, diagnostics: [diagnostic],
                                 content: nil)
          end

          private

          # The repaired SVG is XML text, but Claricle's repair result
          # carries it in a binary (ASCII-8BIT) string for some
          # remediations (e.g. viewbox_generation). Normalize it to UTF-8
          # at the validator boundary so every consumer (inline embedding,
          # inline SVG replacement) gets text it can match and serialize.
          def utf8_text(content)
            return content if content.nil?

            text = content.dup.force_encoding(Encoding::UTF_8)
            text.valid_encoding? ? text : content
          end

          # Claricle's well-formedness gate and deterministic repair.
          # Conformance-only issues (namespace/viewBox) are left to the
          # profile when +report_conformance+ is true; otherwise they are
          # reported as informational diagnostics (the file is still
          # well-formed and safe to embed).
          def base_check(path, report, raw, repair, report_conformance)
            diagnostics = []
            issues = Array(report.issues)
            malformed = issues.any? { |i| i.code.to_s == "svg.not_well_formed" }

            if report.valid == :no
              repair_result = repair ? ::Metanorma::Image.svg_repair(path) : nil
              if repair_result && repair_result.changed
                diagnostics += repair_diagnostics(repair_result, path,
                                                  issues, raw)
                remaining = Array(repair_result.issues)
                still_malformed = remaining.any? do |i|
                  i.code.to_s == "svg.not_well_formed"
                end
                if still_malformed
                  diagnostics += claricle_issue_diagnostics(
                    remaining, path, raw, error: true
                  )
                  return { well_formed: false, valid: false,
                           content: nil, diagnostics: diagnostics }
                end
                unless remaining.empty? || !report_conformance
                  diagnostics += claricle_issue_diagnostics(
                    remaining, path, raw, error: false
                  )
                end
                valid = remaining.none? { |i| i.severity == "error" }
                return { well_formed: true, valid: valid,
                         content: repair_result.output,
                         diagnostics: diagnostics }
              end

              if malformed
                diagnostics += claricle_issue_diagnostics(
                  issues, path, raw, error: true
                )
                return { well_formed: false, valid: false,
                         content: nil, diagnostics: diagnostics }
              end
              if report_conformance
                diagnostics += claricle_issue_diagnostics(
                  issues, path, raw, error: false
                )
              end
              return { well_formed: true, valid: false,
                       content: File.read(path, encoding: "utf-8"),
                       diagnostics: diagnostics }
            end

            if report.valid == :suspicious && report_conformance
              diagnostics += claricle_issue_diagnostics(
                issues, path, raw, error: false
              )
            end
            { well_formed: true, valid: true, content: nil,
              diagnostics: diagnostics }
          end

          def repair_diagnostics(repair_result, path, issues, raw)
            pos = first_position(issues, path, raw)
            Array(repair_result.fixes).map do |fix|
              build_diagnostic(
                code: "STANDOC_77", path: path,
                message: format(REPAIR_TEMPLATE, path,
                                "#{fix.code} - #{fix.message}"),
                line: pos&.first, column: pos&.last,
                severity: 2, policy: "warning",
                remediation: fix.code,
                context: issues.map { |i| "#{i.code}: #{i.message}" }.join("\n")
              )
            end
          end

          def claricle_issue_diagnostics(issues, path, raw, error: false)
            Array(issues).map do |issue|
              line, column = issue_position(issue, path, raw)
              if error && issue.severity == "error"
                build_diagnostic(
                  code: "STANDOC_78", path: path,
                  message: format(INVALID_TEMPLATE, path,
                                  "#{issue.code}: #{issue.message}"),
                  line: line, column: column,
                  severity: 1, policy: "error",
                  remediation: issue.respond_to?(:remediation) ? issue.remediation : nil
                )
              else
                build_diagnostic(
                  code: "STANDOC_79", path: path,
                  message: format(WARNING_TEMPLATE, path,
                                  "#{issue.code}: #{issue.message}"),
                  line: line, column: column,
                  severity: 3, policy: "info"
                )
              end
            end
          end

          def issue_position(issue, path, raw)
            location = issue.respond_to?(:location) ? issue.location : nil
            if location && (location.line || location.column)
              return [location.line, location.column]
            end

            if issue.code.to_s == "svg.not_well_formed"
              if raw && (pos = ::Metanorma::Image.svg_illegal_character_position(raw))
                return pos
              end

              return ::Metanorma::Image.svg_parse_position(path) || [nil, nil]
            end
            [nil, nil]
          end

          def first_position(issues, path, raw)
            issue = Array(issues).find { |i| i.severity == "error" } ||
              Array(issues).first
            issue && issue_position(issue, path, raw)
          end

          def profile_validate(content, profile, path, repair, doc_ids,
doc_anchors)
            result = ::Metanorma::Image.svg_conform_validate(content,
                                                             profile: profile)
            if invalid_needs_remediation?(result, profile, repair)
              remediate(content, profile, path, doc_ids, doc_anchors)
            else
              diagnostics = profile_issues(result.errors, path, "STANDOC_55",
                                           severity: 2, policy: "warning")
              diagnostics += profile_issues(result.warnings, path, "STANDOC_57",
                                            severity: 3, policy: "info")
              diagnostics += reference_issues(result, path, doc_ids,
                                              doc_anchors)
              [result.valid?, content, diagnostics]
            end
          end

          def invalid_needs_remediation?(result, profile, repair)
            repair && !result.valid? && profile.respond_to?(:remediation_count) &&
              profile.remediation_count.positive?
          end

          def remediate(content, profile, path, doc_ids, doc_anchors)
            result = ::Metanorma::Image.svg_conform_validate(content,
                                                             profile: profile)
            document = ::Metanorma::Image.svg_conform_document(content)
            engine = ::Metanorma::Image.svg_conform_remediation_engine(profile)
            remediations = engine.apply_remediations(document, result)
            diagnostics = remediation_diagnostics(remediations, path)
            remediated = document.root.to_xml
            after = ::Metanorma::Image.svg_conform_validate(remediated,
                                                            profile: profile)
            diagnostics += profile_issues(after.errors, path, "STANDOC_56",
                                          severity: 1, policy: "error")
            diagnostics += profile_issues(after.warnings, path, "STANDOC_57",
                                          severity: 3, policy: "info")
            diagnostics += reference_issues(after, path, doc_ids, doc_anchors)
            [after.valid?, remediated, diagnostics]
          end

          def remediation_diagnostics(remediations, path)
            Array(remediations).flat_map do |remediation|
              Array(remediation.changes_made).map do |change|
                message = format(
                  PROFILE_TEMPLATES["STANDOC_58"],
                  remediation.remediation_id, remediation.message,
                  change[:type], change[:message], change[:node]
                )
                build_diagnostic(
                  code: "STANDOC_58", path: path, message: message,
                  severity: 2, policy: "warning",
                  remediation: remediation.remediation_id
                )
              end
            end
          end

          def profile_issues(issues, path, code, severity:, policy:)
            Array(issues).filter_map do |issue|
              next if issue.respond_to?(:violation_type) &&
                issue.violation_type == :reference_violation

              requirement = issue.respond_to?(:requirement_id) ? issue.requirement_id : nil
              element = if issue.respond_to?(:element_name) && issue.element_name
                          " Element: #{issue.element_name}"
                        end
              line = issue.respond_to?(:line) ? issue.line : nil
              column = issue.respond_to?(:column) ? issue.column : nil
              location = line ? " Location: #{line}" : nil
              message = format(PROFILE_TEMPLATES.fetch(code), requirement,
                               issue.message, element, location)
              build_diagnostic(
                code: code, path: path, message: message,
                line: line, column: column, severity: severity, policy: policy,
                remediation: issue.respond_to?(:remediation) ? issue.remediation : nil
              )
            end
          end

          def reference_issues(result, path, doc_ids, doc_anchors)
            return [] if doc_ids.nil? && doc_anchors.nil?
            return [] unless result.respond_to?(:unresolved_internal_references)

            Array(result.unresolved_internal_references).filter_map do |ref|
              value = ref.respond_to?(:value) ? ref.value.to_s : ref.to_s
              val = value.sub(/^#/, "")
              next if (doc_ids && doc_ids.include?(val)) ||
                (doc_anchors && doc_anchors.include?(val))

              line = ref.respond_to?(:line_number) ? ref.line_number : nil
              build_diagnostic(
                code: "STANDOC_59", path: path,
                message: format(PROFILE_TEMPLATES.fetch("STANDOC_59"),
                                value, line),
                line: line, severity: 3, policy: "info"
              )
            end
          end

          def build_diagnostic(code:, path:, message:, severity:, policy:,
                               line: nil, column: nil, remediation: nil,
                               context: nil)
            Metanorma::Diagnostic.new(
              rule_id: code, stage: "validation",
              source_span: Metanorma::Diagnostic::SourceSpan.new(
                file: path, line: line, column: column,
              ),
              severity: severity, policy: policy, message_ref: code,
              message: message, remediation: remediation, context: context
            )
          end
        end
      end
    end
  end
end
