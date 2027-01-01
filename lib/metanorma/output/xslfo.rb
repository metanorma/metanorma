require "mn2pdf"
require "open3"
require_relative "./utils"

module Metanorma
  module Output
    class XslfoPdf < Base
      # One PDF conversion request, sent through the serialized PDF service
      # port bound on Metanorma::Context#pdf_service: the receiver answers
      # on +reply+ with [:ok] or [:error, message]. +label+ names the
      # output for progress reports.
      class Job
        attr_reader :label, :url_path, :output_path, :xsl_stylesheet,
                    :options, :reply

        def initialize(label:, url_path:, output_path:, xsl_stylesheet:,
                       options: {}, reply:)
          @label = label
          @url_path = url_path
          @output_path = output_path
          @xsl_stylesheet = xsl_stylesheet
          @options = options
          @reply = reply
        end
      end

      def convert(url_path, output_path, xsl_stylesheet, options = {})
        return if url_path.nil? || output_path.nil? || xsl_stylesheet.nil?

        service = Metanorma::Context.current.pdf_service
        if service
          reply = Ractor::Port.new
          service.send(Job.new(label: output_path.to_s, url_path: url_path,
                               output_path: output_path,
                               xsl_stylesheet: xsl_stylesheet,
                               options: options, reply: reply))
          status, *rest = reply.receive
          status == :ok or
            raise "PDF rendering failed: #{rest.compact.join(" ")}"
          return
        end

        if Metanorma::Context.current.capture_console
          convert_captured(url_path, output_path, xsl_stylesheet, options)
        else
          Mn2pdf.convert(url_path, output_path, xsl_stylesheet, options)
        end
      end

      private

      # The Mn2pdf.convert path without its console echo (Mn2pdf::Jvm
      # prints the java command and, on failure, the captured logs to
      # stdout). Behavior and exceptions match Mn2pdf.convert.
      def convert_captured(url_path, output_path, xsl_stylesheet, options)
        unless options.is_a?(::Hash)
          return Mn2pdf.convert(url_path, output_path, xsl_stylesheet,
                                options)
        end

        args = Mn2pdf.build_args(url_path, output_path, xsl_stylesheet)
        return unless args

        options = options.dup
        manifest = options.delete(Mn2pdf::FONTS_MANIFEST)
        Mn2pdf.options_to_cmd(options, args)
        if manifest
          Mn2pdf.dump_fontist_manifest_locations(manifest) do |manifest_path|
            args << "--font-manifest" << Mn2pdf.quote(manifest_path)
            run_captured(args)
          end
        else
          run_captured(args)
        end
      end

      def run_captured(args)
        cmd = ["java", *Jvm.options, "-jar", Jvm::MN2PDF_JAR_PATH, *args]
          .join(" ")
        _stdout, stderr, status = Open3.capture3(cmd)
        unless status.success?
          raise StandardError,
                "mn2pdf failed! #{Mn2pdf.parse_error_msg(stderr)}"
        end
        nil
      end
    end
  end
end
