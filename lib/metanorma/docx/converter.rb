# frozen_string_literal: true

module Metanorma
  module Docx
    # Docx.convert behind the call a Word converter answers to,
    # +convert(input_filename, file, debug, output_filename)+, so that the
    # processors and the Asciidoctor converters write :doc and :docx with
    # it. What is written is a .docx file, also when a .doc name is asked.
    class Converter
      # One write at a time: a compile runs its formats on parallel
      # threads, and :doc and :docx name one file.
      LOCK = Thread::Mutex.new

      # @param page_options [Hash] the header, footer and logo keywords of
      #   PageFurniture
      # @param model_cache [Metanorma::Core::PresentationModelCache, nil] the
      #   presentation model cache of the enclosing compile (default: the
      #   cache bound to the current thread)
      def initialize(page_options = {}, model_cache: nil)
        @page_options = page_options
        @model_cache = model_cache
      end

      # +input_filename+ is the presentation XML file; +file+ is its
      # content, read from that file when nil.
      # rubocop:disable-next Style/OptionalBooleanParameter
      def convert(input_filename, file = nil, _debug = false,
                  output_filename = nil)
        xml = file || input_filename
        # a path anchors its own relative images
        base_dir = File.dirname(File.absolute_path(input_filename)) if file
        out = docx_name(output_filename || input_filename)
        with_page_options(input_filename, file) do |options|
          LOCK.synchronize do
            docx_convert(xml, out, base_dir, options)
          end
        end
      end

      private

      def docx_convert(xml, out, base_dir, options)
        Metanorma::Docx.convert(
          xml, out, base_dir:, model_cache: @model_cache, **options
        )
      end

      # Hook for a flavour whose page options depend on the document.
      def with_page_options(_input_filename, _file)
        yield @page_options
      end

      def docx_name(name)
        name.sub(/(\.presentation\.xml|\.xml|\.doc)\z/, ".docx")
      end
    end
  end
end
