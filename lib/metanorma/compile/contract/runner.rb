# frozen_string_literal: true

require "digest"
require "fileutils"
require "lutaml/model"
require "tmpdir"
require_relative "capture_log"
require_relative "artifact"
require_relative "metadata"
require_relative "result"
require_relative "timing"

module Metanorma
  class Compile
    class Contract < ::Lutaml::Model::Serializable
      # Executes one Contract in a private temporary directory and
      # returns its typed Result. Nothing is written to the source
      # document's directory or to the caller's working directory: a path
      # source is read in place, an inline source is staged into the
      # private root, every output and the work root live inside it, and
      # the root is removed before the Result is returned.
      class Runner
        SUPPORTED_FRONTENDS = ["model"].freeze
        SUPPORTED_SOURCE_EXTENSIONS = %w[.adoc .sel .xml].freeze
        TEMP_PREFIX = "metanorma-contract-"

        MEDIA_TYPES = {
          ".xml" => "application/xml",
          ".html" => "text/html",
          ".htm" => "text/html",
          ".pdf" => "application/pdf",
          ".json" => "application/json",
          ".rxl" => "application/xml",
          ".docx" => "application/vnd.openxmlformats-officedocument." \
                     "wordprocessingml.document",
          ".doc" => "application/msword",
          ".zip" => "application/zip",
          ".txt" => "text/plain",
        }.freeze

        SEMANTICS = {
          "xml" => "semantic-xml",
          "presentation" => "presentation-xml",
          "rxl" => "relaton-xml",
          "json" => "metanorma-json",
          "mko" => "metanorma-mko",
          "html" => "html-document",
          "pdf" => "pdf-document",
          "doc" => "word-document",
          "docx" => "word-document",
        }.freeze

        MODEL_FORMATS = %w(xml presentation).freeze

        def initialize(contract)
          @contract = contract
          @requested_outputs = normalize_outputs(contract.outputs)
        end

        def call
          @started = monotonic
          @errors = []
          @diagnostics = []
          @diagnostic_keys = {}
          @timings = []
          @artifacts = []
          @missing_outputs = []
          @flavor = nil
          @source_name = nil
          @source_digest = nil
          @last_stage = nil
          @timing_mutex = Mutex.new
          @stage_starts = []

          perform
          @duration = monotonic - @started
          finish
        rescue StandardError => e
          record_exception(e)
          @duration = monotonic - @started
          finish
        end

        private

        # Bind a capture logger for the whole execution, including flavor
        # resolution, so Metanorma::Util.log never writes to stdout. The
        # caller's Ractor configuration is restored on return (profiling
        # appends :info to the logs allowlist).
        def perform
          context = Metanorma::Context.current
          previous_logger = context.logger
          previous_capture = context.capture_console
          previous_logs = Metanorma.configuration.logs
          context.logger = Contract::CaptureLogger.new
          context.capture_console = true
          run_perform
        ensure
          if context
            context.logger = previous_logger
            context.capture_console = previous_capture
            Metanorma.configuration.logs = previous_logs
          end
        end

        def run_perform
          validate_request or return
          resolved = resolve_flavor or return
          @flavor = resolved

          Dir.mktmpdir(TEMP_PREFIX) do |temp_root|
            source_path, base_dir = stage_source(temp_root)
            source_path or return

            output_dir = File.join(temp_root, "output")
            work_dir = File.join(temp_root, "work")
            FileUtils.mkdir_p([output_dir, work_dir])
            run_compile(source_path, base_dir, output_dir, work_dir)
            collect_artifacts
          end
        end

        # -- request validation --------------------------------------------

        def validate_request
          ok = true
          ok = false unless validate_source
          ok = false unless validate_flavor
          ok = false unless validate_frontend
          ok = false unless validate_outputs
          ok = false unless validate_options
          ok
        end

        def validate_source
          document = @contract.document.to_s.strip
          has_document = !document.empty?
          has_source = !@contract.source.nil?

          if has_document && has_source
            return record_error(
              "CONTRACT_SOURCE_CONFLICT",
              "contract specifies both `document` and `source`; " \
              "provide exactly one",
            )
          end
          unless has_document || has_source
            return record_error(
              "CONTRACT_SOURCE_MISSING",
              "contract requires `document` (a source path) or `source` " \
              "(inline content)",
            )
          end

          if has_document
            validate_document_path(document)
          else
            validate_inline_source
          end
        end

        def validate_document_path(document)
          path = File.expand_path(document)
          unless File.file?(path)
            return record_error(
              "CONTRACT_DOCUMENT_NOT_FOUND",
              "source document `#{document}` does not exist or is not a file",
            )
          end

          ext = File.extname(path)
          unless SUPPORTED_SOURCE_EXTENSIONS.include?(ext)
            return record_error(
              "CONTRACT_SOURCE_FORMAT",
              "unsupported source extension `#{ext}` for `#{document}`; " \
              "supported: #{SUPPORTED_SOURCE_EXTENSIONS.join(', ')}",
            )
          end

          @source_name = File.basename(path)
          true
        end

        def validate_inline_source
          name = @contract.filename.to_s.strip
          name = "document.adoc" if name.empty?
          name = File.basename(name)
          ext = File.extname(name)
          if ext.empty?
            name = "#{name}.adoc"
          elsif !SUPPORTED_SOURCE_EXTENSIONS.include?(ext)
            return record_error(
              "CONTRACT_SOURCE_FORMAT",
              "unsupported source extension `#{ext}` for `#{name}`; " \
              "supported: #{SUPPORTED_SOURCE_EXTENSIONS.join(', ')}",
            )
          end
          @source_name = name
          true
        end

        def validate_flavor
          return true unless flavor_requested.empty?

          record_error(
            "CONTRACT_FLAVOR_MISSING",
            "contract requires `flavor` (the standard type, e.g. `generic`)",
          )
        end

        def validate_frontend
          return true if SUPPORTED_FRONTENDS.include?(frontend_value)

          record_error(
            "CONTRACT_FRONTEND_UNSUPPORTED",
            "unsupported frontend `#{frontend_value}`; supported: " \
            "#{SUPPORTED_FRONTENDS.join(', ')}",
          )
        end

        def validate_outputs
          return true unless @requested_outputs.empty?

          record_error(
            "CONTRACT_OUTPUTS_EMPTY",
            "contract requires at least one requested output format",
          )
        end

        def validate_options
          opts = @contract.options
          if opts.install_fonts && !opts.agree_to_terms
            return record_error(
              "CONTRACT_FONTIST_CONSENT",
              "install_fonts: true requires agree_to_terms: true",
            )
          end
          true
        end

        # -- flavor resolution ---------------------------------------------

        def resolve_flavor
          log = Contract::CaptureLog.new
          canonical = Metanorma::Core::FlavorLoader.load_flavor(
            flavor_requested.to_sym, log: log, on_failure: :raise
          )
          log_diagnostics(log)
          canonical
        rescue Metanorma::Core::FlavorLoader::FlavorLoadError => e
          log_diagnostics(log || Contract::CaptureLog.new)
          error_diagnostic = e.diagnostic || DiagnosticBuilder.build(
            rule_id: "METANORMA_FLAVOR_LOAD", stage: "parse",
            message: e.message
          )
          add_diagnostic(error_diagnostic)
          @errors << e.message
          nil
        end

        def log_diagnostics(log)
          log.diagnostics.each { |diagnostic| add_diagnostic(diagnostic) }
        end

        # -- source staging ------------------------------------------------

        # A path source is compiled in place (read only), so its
        # docfile-relative includes and assets resolve against the
        # document's own directory. Every output and work file still goes
        # to the private temporary root; a document header asking for a
        # source-relative side output (`:relaton-output-file:`) is
        # redirected to the temporary root by compile_options. Inline
        # source is written to the private root.
        def stage_source(temp_root)
          if document_path
            path = File.expand_path(document_path)
            @source_digest = Digest::SHA256.hexdigest(File.binread(path))
            [path, resolved_base_dir(File.dirname(path))]
          else
            source_dir = File.join(temp_root, "source")
            FileUtils.mkdir_p(source_dir)
            staged = File.join(source_dir, @source_name)
            File.binwrite(staged, @contract.source.to_s)
            @source_digest = Digest::SHA256.hexdigest(File.binread(staged))
            [staged, resolved_base_dir(source_dir)]
          end
        rescue SystemCallError => e
          record_error(
            "CONTRACT_SOURCE_STAGING",
            "cannot stage source document: #{e.message}",
          )
          [nil, nil]
        end

        def resolved_base_dir(default)
          raw = @contract.base_dir.to_s.strip
          raw.empty? ? default : File.expand_path(raw)
        end

        # -- compile -------------------------------------------------------

        def run_compile(source_path, base_dir, output_dir, work_dir)
          log = Contract::CaptureLog.new
          context = Metanorma::Context.current
          previous_reporter = context.stage_reporter
          context.stage_reporter = stage_reporter
          compile = Metanorma::Compile.new(log: log, on_error: :return)
          @compile = compile

          begin
            compile.compile(
              source_path,
              compile_options(source_path, base_dir, output_dir, work_dir),
            )
          rescue SystemExit => e
            record_compile_abort(e)
          rescue StandardError => e
            record_exception(e)
          ensure
            context.stage_reporter = previous_reporter
          end

          log_diagnostics(log)
          merge_compile_errors(compile)
        end

        def compile_options(source_path, base_dir, output_dir, work_dir)
          opts = @contract.options
          options = {
            type: flavor_requested.to_sym,
            extension_keys: @requested_outputs.map(&:to_sym),
            output_dir: output_dir,
            work_dir: work_dir,
            base_dir: base_dir,
            baseassetpath: base_asset_path(base_dir),
            frontend: frontend_value,
            profile: @contract.profile ? true : false,
            agree_to_terms: opts.agree_to_terms,
            install_fonts: opts.install_fonts,
            continue_without_fonts: opts.continue_without_fonts,
            novalid: !@contract.validation.enabled,
          }
          options[:unresolved_eref_markers] = true if
            opts.unresolved_eref_markers
          options[:fonts] = opts.fonts.to_s unless opts.fonts.to_s.empty?
          unless opts.filename_template.to_s.empty?
            options[:filename_template] = opts.filename_template
          end
          relaton = source_relaton_output(source_path, output_dir)
          options[:relaton] = relaton if relaton
          options[:docfile] = virtual_docfile(base_dir)
          options
        end

        # An inline source is staged in the private root, but when the
        # caller gave a base_dir its docfile-relative includes and assets
        # resolve there (read only) rather than in the staging directory.
        def virtual_docfile(base_dir)
          return nil if document_path
          return nil if @contract.base_dir.to_s.strip.empty?

          File.join(base_dir, @source_name)
        end

        # A document header may request a Relaton export next to the
        # source (`:relaton-output-file:`); anchor it in the private
        # output directory so the compile never writes beside the source.
        def source_relaton_output(source_path, output_dir)
          return nil unless File.extname(source_path) == ".adoc"

          content = File.read(source_path, encoding: "utf-8")
          relaton = Metanorma::Input::Header
            .extract_metanorma_options(content)[:relaton]
          return nil if relaton.nil? || relaton.empty?

          File.join(output_dir, File.basename(relaton))
        end

        def base_asset_path(base_dir)
          raw = @contract.options.base_asset_path.to_s.strip
          raw.empty? ? base_dir : File.expand_path(raw, base_dir)
        end

        def stage_reporter
          lambda do |name, phase, seconds = nil, completed = nil|
            key = name.to_s
            @timing_mutex.synchronize do
              if phase == :start
                @stage_starts << [key, monotonic]
              else
                t0 = take_stage_start(key)
                elapsed = seconds || (t0 ? monotonic - t0 : 0.0)
                @timings << Timing.new(
                  name: key,
                  seconds: elapsed.to_f.round(6),
                  completed: completed != false,
                )
                @last_stage = key
              end
            end
          end
        end

        def take_stage_start(key)
          index = @stage_starts.rindex { |entry| entry[0] == key }
          index ? @stage_starts.delete_at(index)[1] : nil
        end

        def record_compile_abort(exit_error)
          message = exit_error.message.to_s.strip
          message = "metanorma compile aborted" if message.empty?
          record_error(
            "CONTRACT_COMPILE_ABORT", message,
            stage: current_stage, error: message
          )
        end

        def merge_compile_errors(compile)
          compile.errors.each do |message|
            next if message.to_s.empty?

            @errors << message
            explained = @diagnostics.any? do |d|
              d.policy == "error" &&
                (d.message == message ||
                  message.include?(d.message.to_s))
            end
            next if explained

            add_diagnostic(DiagnosticBuilder.build(
                             rule_id: "COMPILE_OUTPUT_ERROR",
                             stage: "presentation", message: message
                           ))
          end
        end

        # -- artifact collection -------------------------------------------

        def collect_artifacts
          @requested_outputs.each do |format|
            path = @compile&.output_path(format)
            if path && File.file?(path) && File.size(path).positive?
              @artifacts << build_artifact(format, path)
            else
              @missing_outputs << format
              record_error(
                "CONTRACT_ARTIFACT_MISSING",
                "requested output `#{format}` was not produced",
                stage: "presentation",
              )
            end
          end
        end

        def build_artifact(format, path)
          content = File.binread(path)
          Artifact.new(
            format: format,
            name: File.basename(path),
            media_type: media_type_for(path),
            semantics: semantics_for(format),
            model_flavor: (MODEL_FORMATS.include?(format) ? @flavor.to_s : nil),
            content: content,
            size: content.bytesize,
            digest: Digest::SHA256.hexdigest(content),
            digest_algorithm: "sha256",
          )
        end

        def media_type_for(path)
          MEDIA_TYPES.fetch(File.extname(path).downcase,
                            "application/octet-stream")
        end

        def semantics_for(format)
          SEMANTICS.fetch(format, format)
        end

        # -- result assembly -----------------------------------------------

        def finish
          error_messages = @diagnostics.select { |d| d.policy == "error" }
            .map(&:message)
          errors = (error_messages + @errors)
            .reject { |message| message.to_s.empty? }
            .uniq
          status = result_status(errors, error_messages)
          Result.new(
            status: status,
            artifacts: @artifacts,
            diagnostics: @diagnostics,
            errors: errors,
            metadata: metadata,
          )
        end

        def result_status(errors, error_messages)
          return Result::STATUS_OK if errors.empty? && error_messages.empty? &&
            @missing_outputs.empty?
          return Result::STATUS_FAILED if @artifacts.empty?

          Result::STATUS_PARTIAL
        end

        def metadata
          Metadata.new(
            document: @contract.document,
            source_name: @source_name,
            source_digest: @source_digest,
            requested_flavor: @contract.flavor,
            flavor: @flavor&.to_s,
            frontend: frontend_value,
            outputs: @requested_outputs,
            validation_enabled: @contract.validation.enabled,
            profile: @contract.profile ? true : false,
            metanorma_version: Metanorma::VERSION,
            duration_seconds: @duration&.to_f,
            timings: @timings,
          )
        end

        # -- diagnostics and errors ----------------------------------------

        def record_error(rule_id, message, stage: "parse", error: nil)
          @errors << (error || message)
          add_diagnostic(DiagnosticBuilder.build(
                           rule_id: rule_id, stage: stage, message: message,
                         ))
          nil
        end

        def record_exception(exception)
          message = "#{exception.class}: #{exception.message}"
          @errors << message
          add_diagnostic(Metanorma::Diagnostic.from_exception(
                           exception, stage: current_stage
                         ))
          nil
        end

        def add_diagnostic(diagnostic)
          key = [diagnostic.rule_id, diagnostic.stage, diagnostic.message]
          return diagnostic if @diagnostic_keys[key]

          @diagnostic_keys[key] = true
          @diagnostics << diagnostic
          diagnostic
        end

        def current_stage
          name = @last_stage.to_s
          return "parse" if name.empty? ||
            %w(semantic relaton/extract).include?(name)
          return "validation" if name == "validation"
          return "parse" if name.start_with?("parse")

          "presentation"
        end

        # -- helpers -------------------------------------------------------

        def normalize_outputs(outputs)
          Array(outputs).map { |format| format.to_s.strip.downcase }
            .reject(&:empty?).uniq
        end

        def document_path
          raw = @contract.document.to_s.strip
          raw.empty? ? nil : raw
        end

        def flavor_requested
          @contract.flavor.to_s.strip
        end

        def frontend_value
          raw = @contract.frontend.to_s.strip
          raw.empty? ? "model" : raw
        end

        def monotonic
          Process.clock_gettime(Process::CLOCK_MONOTONIC)
        end
      end

      # Builds the contract-level error Diagnostics in one place.
      module DiagnosticBuilder
        module_function

        def build(rule_id:, stage:, message:, severity: 1,
                  context: nil)
          Metanorma::Diagnostic.new(
            rule_id: rule_id, stage: stage, severity: severity,
            policy: Metanorma::Diagnostic::SEVERITY_POLICY[severity],
            message_ref: rule_id, message: message, context: context
          )
        end
      end
    end
  end
end
