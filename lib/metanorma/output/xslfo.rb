require "mn2pdf"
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

        Mn2pdf.convert(url_path, output_path, xsl_stylesheet, options)
      end
    end
  end
end
